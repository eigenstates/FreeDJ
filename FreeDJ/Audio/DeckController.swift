import AVFoundation
import Combine
import os.log

private let log = Logger(subsystem: "com.eigenstates.FreeDJ", category: "DeckController")

enum DeckID { case a, b }

/// Controls a single DJ deck: playback, EQ, time-pitch, volume, pan.
final class DeckController: ObservableObject {

    let id: DeckID

    // MARK: - AVAudio nodes (read by AudioEngine to build graph)
    let playerNode    = AVAudioPlayerNode()
    let timePitchNode = AVAudioUnitTimePitch()
    let eqNode        = AVAudioUnitEQ(numberOfBands: 3)
    let faderNode     = AVAudioMixerNode()
    let mixerNode     = AVAudioMixerNode()

    var nodes: [AVAudioNode] { [playerNode, timePitchNode, eqNode, faderNode, mixerNode] }

    // MARK: - Published state
    @Published var fileName: String = "No file loaded"
    @Published var isPlaying: Bool  = false
    @Published private(set) var playbackCompletionCount = 0
    @Published var isCueActive: Bool = false {
        didSet { onCueChanged?(self) }
    }
    @Published var volume: Float = 0.8 {
        didSet { faderNode.outputVolume = volume }
    }
    @Published var pan: Float = 0.0 {
        didSet { mixerNode.pan = pan }
    }
    @Published var eqHigh: Float = 0.0 {
        didSet { eqNode.bands[2].gain = eqHigh; updateEffectBypass() }
    }
    @Published var eqMid: Float = 0.0 {
        didSet { eqNode.bands[1].gain = eqMid; updateEffectBypass() }
    }
    @Published var eqLow: Float = 0.0 {
        didSet { eqNode.bands[0].gain = eqLow; updateEffectBypass() }
    }
    @Published var detectedBPM: Double? = nil
    @Published var tempo: Float = 0.0 {            // ±10 % offset; pitch-preserving time-stretch
        didSet {
            timePitchNode.rate = max(0.5, min(2.0, 1.0 + tempo / 100.0))
            updateEffectBypass()
        }
    }
    @Published var duration: Double = 0
    @Published var currentPosition: Double = 0   // updated externally by WaveformData timer
    @Published var isLoading: Bool = false
    @Published var outputLevel: Float = 0  // Set by AudioEngine metering tap
    @Published var waveformPeaks: [Float] = []  // Downsampled peaks; no full buffer kept

    // MARK: - Internal
    private var audioFile: AVAudioFile?
    /// The URL of the currently loaded audio file. Used by cue monitoring.
    private(set) var loadedFileURL: URL?
    private var startSampleTime: AVAudioFramePosition = 0
    var pausedPosition: AVAudioFramePosition = 0
    var sampleRate: Double = 44100
    private var playbackGeneration: Int = 0
    private var loadGeneration = UUID()
    private let analysisQueue = DispatchQueue(label: "FreeDJ.deckAnalysis", qos: .utility)
    private var analysisWork: DispatchWorkItem?

    /// Callbacks set by AudioEngine
    var onCueChanged: ((DeckController) -> Void)?
    var onMetadataLoaded: ((URL, TimeInterval, Double?) -> Void)?
    var cachedBPM: ((URL) -> Double?)?
    var audioEngine: AVAudioEngine?

    // MARK: - Init
    init(id: DeckID) {
        self.id = id
        configureEQ()
        updateEffectBypass()
    }

    /// Skips processing for effects that would leave the signal unchanged.
    private func updateEffectBypass() {
        timePitchNode.bypass = tempo == 0
        eqNode.bypass = eqHigh == 0 && eqMid == 0 && eqLow == 0
    }

    private func configureEQ() {
        // Band 0: Low shelf  100 Hz ±12 dB
        eqNode.bands[0].filterType  = .lowShelf
        eqNode.bands[0].frequency   = 100
        eqNode.bands[0].gain        = 0
        eqNode.bands[0].bypass      = false
        // Band 1: Parametric 1000 Hz ±12 dB
        eqNode.bands[1].filterType  = .parametric
        eqNode.bands[1].frequency   = 1000
        eqNode.bands[1].bandwidth   = 1.0
        eqNode.bands[1].gain        = 0
        eqNode.bands[1].bypass      = false
        // Band 2: High shelf 10000 Hz ±12 dB
        eqNode.bands[2].filterType  = .highShelf
        eqNode.bands[2].frequency   = 10000
        eqNode.bands[2].gain        = 0
        eqNode.bands[2].bypass      = false
    }



    // MARK: - File Loading
    func load(url: URL, knownBPM: Double? = nil) {
        let knownBPM = knownBPM ?? cachedBPM?(url)
        analysisWork?.cancel()
        pause()
        playerNode.stop()
        playbackGeneration += 1
        let generation = UUID()
        loadGeneration = generation
        audioFile = nil
        loadedFileURL = nil
        duration = 0
        detectedBPM = knownBPM
        pausedPosition = 0
        currentPosition = 0
        isLoading = true
        waveformPeaks = []
        let loadingName = url.deletingPathExtension().lastPathComponent
        fileName = loadingName

        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            guard let self else { return }
            do {
                let file = try AVAudioFile(forReading: url)
                let nativeFormat = file.processingFormat
                let totalFrames = file.length
                let fileDuration = Double(totalFrames) / nativeFormat.sampleRate
                DispatchQueue.main.async {
                    guard self.loadGeneration == generation else { return }
                    self.audioFile = file
                    self.loadedFileURL = url
                    self.sampleRate = nativeFormat.sampleRate
                    self.duration = fileDuration
                    self.isLoading = false
                    self.onMetadataLoaded?(url, fileDuration, knownBPM)
                    let analysis = DispatchWorkItem { [weak self] in
                        self?.analyze(url: url, knownBPM: knownBPM, generation: generation)
                    }
                    self.analysisWork = analysis
                    self.analysisQueue.async(execute: analysis)
                }
            } catch {
                log.error("[\(url.lastPathComponent)] load failed: \(error.localizedDescription)")
                DispatchQueue.main.async {
                    guard self.loadGeneration == generation else { return }
                    self.fileName = "No file loaded"
                    self.isLoading = false
                }
            }
        }
    }

    private func analyze(url: URL, knownBPM: Double?, generation: UUID) {
            do {
                // Analysis must not seek the AVAudioFile used by the player.
                let file = try AVAudioFile(forReading: url)
                let nativeFormat = file.processingFormat
                let totalFrames = file.length
                let fileDuration = Double(totalFrames) / nativeFormat.sampleRate

                guard let floatFormat = AVAudioFormat(commonFormat: .pcmFormatFloat32,
                                                       sampleRate: nativeFormat.sampleRate,
                                                       channels: nativeFormat.channelCount,
                                                       interleaved: false) else {
                    log.error("[\(url.lastPathComponent)] AVAudioFormat creation failed – sr=\(nativeFormat.sampleRate) ch=\(nativeFormat.channelCount)")
                    return
                }

                // --- BPM: read 30 s from 20% into track (skipped when already known) ---
                let bpm: Double?
                if let known = knownBPM {
                    bpm = known
                } else {
                    let bpmFrames = AVAudioFrameCount(
                        min(AVAudioFramePosition(nativeFormat.sampleRate * 30), totalFrames))
                    let bpmStart = min(AVAudioFramePosition(Double(totalFrames) * 0.20),
                                      totalFrames - AVAudioFramePosition(bpmFrames))
                    file.framePosition = max(0, bpmStart)
                    if let bpmBuf = AVAudioPCMBuffer(pcmFormat: floatFormat, frameCapacity: bpmFrames) {
                        try file.read(into: bpmBuf, frameCount: bpmFrames)
                        bpm = BPMAnalyzer.analyze(buffer: bpmBuf)
                    } else {
                        bpm = nil
                    }
                }

                DispatchQueue.main.async {
                    guard self.loadGeneration == generation else { return }
                    self.detectedBPM = bpm
                    self.onMetadataLoaded?(url, self.duration, bpm)
                }

                // --- Waveform peaks via AVAssetReader ---
                // Two-stage bucketing: accumulate into fixed-size raw buckets while reading,
                // then downsample to peakCount after. This decouples bucket assignment from
                // file.length (which over/under-estimates for compressed "estimated duration"
                // files), so the waveform always represents 100% of the decoded audio.
                let peakCount = 2000
                var peaks = [Float](repeating: 0, count: peakCount)

                let waveformAsset = AVURLAsset(url: url, options: [AVURLAssetPreferPreciseDurationAndTimingKey: false])
                if let audioTrack = waveformAsset.tracks(withMediaType: .audio).first,
                   let assetReader = try? AVAssetReader(asset: waveformAsset) {
                    let readerSettings: [String: Any] = [
                        AVFormatIDKey: kAudioFormatLinearPCM,
                        AVSampleRateKey: nativeFormat.sampleRate,
                        AVNumberOfChannelsKey: 1,
                        AVLinearPCMBitDepthKey: 32,
                        AVLinearPCMIsFloatKey: true,
                        AVLinearPCMIsBigEndianKey: false,
                        AVLinearPCMIsNonInterleaved: false
                    ]
                    let trackOutput = AVAssetReaderTrackOutput(track: audioTrack, outputSettings: readerSettings)
                    trackOutput.alwaysCopiesSampleData = false
                    assetReader.add(trackOutput)
                    if assetReader.startReading() {
                        let rawBucketSize = 512
                        var rawPeaks = [Float]()
                        rawPeaks.reserveCapacity(40000)
                        var globalFrame = 0
                        while let sampleBuf = trackOutput.copyNextSampleBuffer() {
                            guard let blockBuf = CMSampleBufferGetDataBuffer(sampleBuf) else { continue }
                            let frameCount = CMSampleBufferGetNumSamples(sampleBuf)
                            var rawPtr: UnsafeMutablePointer<CChar>? = nil
                            var totalLen = 0
                            guard CMBlockBufferGetDataPointer(blockBuf, atOffset: 0, lengthAtOffsetOut: nil,
                                                              totalLengthOut: &totalLen, dataPointerOut: &rawPtr) == noErr,
                                  let ptr = rawPtr else { continue }
                            let floatCount = totalLen / MemoryLayout<Float>.size
                            let floatPtr = UnsafeRawPointer(ptr).bindMemory(to: Float.self, capacity: floatCount)
                            for f in 0..<min(frameCount, floatCount) {
                                let rawBucket = (globalFrame + f) / rawBucketSize
                                while rawBucket >= rawPeaks.count { rawPeaks.append(0) }
                                rawPeaks[rawBucket] = max(rawPeaks[rawBucket], abs(floatPtr[f]))
                            }
                            globalFrame += frameCount
                        }
                        if assetReader.status == .failed {
                            log.error("[\(url.lastPathComponent)] AVAssetReader error: \(assetReader.error?.localizedDescription ?? "unknown")")
                        }
                        // Downsample rawPeaks → final 2000-bucket peaks
                        let rawCount = rawPeaks.count
                        if rawCount >= peakCount {
                            for i in 0..<peakCount {
                                let start = i * rawCount / peakCount
                                let end = (i + 1) * rawCount / peakCount
                                for j in start..<end {
                                    peaks[i] = max(peaks[i], rawPeaks[j])
                                }
                            }
                        } else if rawCount > 0 {
                            for j in 0..<rawCount {
                                peaks[j * peakCount / rawCount] = max(peaks[j * peakCount / rawCount], rawPeaks[j])
                            }
                        }
                    } else {
                        log.error("[\(url.lastPathComponent)] AVAssetReader failed to start: \(assetReader.error?.localizedDescription ?? "unknown")")
                    }
                } else {
                    log.error("[\(url.lastPathComponent)] AVAssetReader init failed — no audio track or reader unavailable")
                }

                log.info("[\(url.lastPathComponent)] loaded – \(String(format: "%.1f", fileDuration))s sr=\(nativeFormat.sampleRate) bpm=\(bpm.map { String(format: "%.0f", $0) } ?? "nil") peakMax=\(peaks.max() ?? 0)")
                DispatchQueue.main.async {
                    guard self.loadGeneration == generation else { return }
                    self.detectedBPM    = bpm
                    self.waveformPeaks  = peaks
                    self.onMetadataLoaded?(url, self.duration, bpm)
                }
            } catch {
                log.error("[\(url.lastPathComponent)] analysis failed: \(error.localizedDescription)")
            }
    }

    // MARK: - Transport
    func play() {
        guard let file = audioFile else { return }
        let startFrame = pausedPosition
        let remainingFrames = AVAudioFrameCount(file.length) - AVAudioFrameCount(startFrame)
        guard remainingFrames > 0 else { return }

        playbackGeneration += 1
        let generation = playbackGeneration

        playerNode.stop()
        playerNode.scheduleSegment(
            file,
            startingFrame: startFrame,
            frameCount: remainingFrames,
            at: nil,
            completionCallbackType: .dataPlayedBack
        ) { [weak self] _ in
            DispatchQueue.main.async {
                guard let self, self.playbackGeneration == generation else { return }
                self.isPlaying = false
                self.pausedPosition = 0
                self.currentPosition = 0
                self.playbackCompletionCount += 1
            }
        }
        playerNode.play()
        isPlaying = true
    }

    func pause() {
        guard isPlaying else { return }
        playbackGeneration += 1  // invalidate any pending completion handler
        if let nodeTime = playerNode.lastRenderTime,
           let playerTime = playerNode.playerTime(forNodeTime: nodeTime) {
            pausedPosition = pausedPosition + playerTime.sampleTime
        }
        playerNode.stop()
        isPlaying = false
        currentPosition = Double(pausedPosition) / sampleRate  // freeze playhead at pause point
    }

    func togglePlayPause() {
        isPlaying ? pause() : play()
    }

    func seekTo(fraction: Double) {
        guard let file = audioFile else { return }
        let wasPlaying = isPlaying
        pausedPosition = AVAudioFramePosition(Double(file.length) * fraction.clamped(to: 0...1))
        currentPosition = fraction * duration
        if wasPlaying {
            play()  // play() calls playerNode.stop() internally
        }
    }

    func rewindToBeginning() {
        seekTo(fraction: 0.0)
    }

    /// Schedules the current track position on an external player node (cue engine).
    /// The player must already be attached to a separate AVAudioEngine.
    func scheduleCuePlayback(on playerNode: AVAudioPlayerNode) {
        guard let file = audioFile else { return }
        let startFrame = AVAudioFramePosition(max(0, currentPosition * sampleRate))
        let frameCount = AVAudioFrameCount(max(0, Int64(file.length) - startFrame))
        guard frameCount > 0 else { return }
        playerNode.stop()
        playerNode.scheduleSegment(file, startingFrame: startFrame,
                                   frameCount: frameCount, at: nil)
        playerNode.play()
    }
}

private extension Double {
    func clamped(to range: ClosedRange<Double>) -> Double {
        min(max(self, range.lowerBound), range.upperBound)
    }
}
