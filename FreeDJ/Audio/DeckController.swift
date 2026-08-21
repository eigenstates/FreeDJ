import AVFoundation
import Combine

enum DeckID { case a, b }

/// Controls a single DJ deck: playback, EQ, time-pitch, volume, pan.
final class DeckController: ObservableObject {

    let id: DeckID

    // MARK: - AVAudio nodes (read by AudioEngine to build graph)
    let playerNode    = AVAudioPlayerNode()
    let timePitchNode = AVAudioUnitTimePitch()
    let eqNode        = AVAudioUnitEQ(numberOfBands: 3)
    let mixerNode     = AVAudioMixerNode()

    var nodes: [AVAudioNode] { [playerNode, timePitchNode, eqNode, mixerNode] }

    // MARK: - Published state
    @Published var fileName: String = "No file loaded"
    @Published var isPlaying: Bool  = false
    @Published var isCueActive: Bool = false {
        didSet { onCueChanged?(self) }
    }
    @Published var isBeatMatchEnabled: Bool = false {
        didSet { onBeatMatchChanged?(self) }
    }
    @Published var volume: Float = 0.8 {
        didSet { mixerNode.volume = volume }
    }
    @Published var pan: Float = 0.0 {
        didSet { mixerNode.pan = pan }
    }
    @Published var eqHigh: Float = 0.0 {
        didSet { eqNode.bands[2].gain = eqHigh }
    }
    @Published var eqMid: Float = 0.0 {
        didSet { eqNode.bands[1].gain = eqMid }
    }
    @Published var eqLow: Float = 0.0 {
        didSet { eqNode.bands[0].gain = eqLow }
    }
    @Published var detectedBPM: Double? = nil
    @Published var duration: Double = 0
    @Published var currentPosition: Double = 0   // updated externally by WaveformData timer
    @Published var isLoading: Bool = false
    @Published var outputLevel: Float = 0  // Real-time output level (0-1)

    // MARK: - Internal
    private var audioFile: AVAudioFile?
    @Published var audioBuffer: AVAudioPCMBuffer?
    private var startSampleTime: AVAudioFramePosition = 0
    var pausedPosition: AVAudioFramePosition = 0
    var sampleRate: Double = 44100
    private var playbackGeneration: Int = 0
    private var meterTimer: AnyCancellable?
    private var bufferRMSLevel: Float = 0  // RMS level of the loaded buffer

    /// Callbacks set by AudioEngine
    var onCueChanged: ((DeckController) -> Void)?
    var onBeatMatchChanged: ((DeckController) -> Void)?
    var audioEngine: AVAudioEngine?

    // MARK: - Init
    init(id: DeckID) {
        self.id = id
        configureEQ()
        
        // Start metering timer (30 Hz)
        meterTimer = Timer.publish(every: 1.0 / 30, on: .main, in: .common)
            .autoconnect()
            .sink { [weak self] _ in
                self?.updateOutputLevel()
            }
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

    // MARK: - Metering
    private func calculateRMS(buffer: AVAudioPCMBuffer) -> Float {
        guard let floatData = buffer.floatChannelData else { return 0 }
        let channels = Int(buffer.format.channelCount)
        let frames = Int(buffer.frameLength)
        guard channels > 0, frames > 0 else { return 0 }
        
        var sumSquares: Float = 0
        for ch in 0..<channels {
            for f in 0..<frames {
                let sample = floatData[ch][f]
                sumSquares += sample * sample
            }
        }
        
        let rms = sqrt(sumSquares / Float(channels * frames))
        return min(1.0, rms * 2.0)  // Normalize to 0-1 range
    }
    
    func updateOutputLevel() {
        guard isPlaying, let buffer = audioBuffer else {
            outputLevel = 0  // Reset to zero when not playing
            return
        }
        
        // Convert current playback time to frame number
        let currentFrame = Int(currentPosition * sampleRate)
        let sampleWindow = 2048  // ~23ms at 44.1kHz
        let startFrame = max(0, currentFrame - sampleWindow / 2)
        let endFrame = min(Int(buffer.frameLength), currentFrame + sampleWindow / 2)
        
        guard endFrame > startFrame, let floatData = buffer.floatChannelData else {
            // If we can't read the buffer, use average RMS
            let targetLevel = bufferRMSLevel * volume
            outputLevel = outputLevel * 0.4 + targetLevel * 0.6
            return
        }
        
        let channels = Int(buffer.format.channelCount)
        guard channels > 0 else { return }
        
        var sumSquares: Float = 0
        let frameCount = endFrame - startFrame
        
        for ch in 0..<channels {
            for f in startFrame..<endFrame {
                let sample = floatData[ch][f]
                sumSquares += sample * sample
            }
        }
        
        let rms = sqrt(sumSquares / Float(channels * frameCount))
        let targetLevel = min(1.0, rms * 2.0) * volume  // Scale by fader volume
        
        // More responsive damping (0.4 = 40% old, 60% new)
        outputLevel = outputLevel * 0.4 + targetLevel * 0.6
    }

    // MARK: - File Loading
    func load(url: URL, knownBPM: Double? = nil) {
        pause()
        pausedPosition = 0
        currentPosition = 0
        isLoading = true
        let loadingName = url.deletingPathExtension().lastPathComponent
        fileName = loadingName  // show name immediately so overlay can display it

        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            guard let self else { return }
            do {
                let file = try AVAudioFile(forReading: url)
                let nativeFormat = file.processingFormat
                let frameCount = AVAudioFrameCount(file.length)
                
                // Create float format (required for waveform rendering and BPM analysis)
                guard let floatFormat = AVAudioFormat(commonFormat: .pcmFormatFloat32, 
                                                       sampleRate: nativeFormat.sampleRate, 
                                                       channels: nativeFormat.channelCount, 
                                                       interleaved: false) else {
                    DispatchQueue.main.async { self.isLoading = false }
                    return
                }
                
                guard let buffer = AVAudioPCMBuffer(pcmFormat: floatFormat, frameCapacity: frameCount) else {
                    DispatchQueue.main.async { self.isLoading = false }
                    return
                }
                
                try file.read(into: buffer)
                let fileDuration = Double(file.length) / nativeFormat.sampleRate

                // Use library-index BPM if available; otherwise analyse a 60s sample
                let bpm: Double?
                if let known = knownBPM {
                    bpm = known
                } else {
                    let maxAnalysisFrames = AVAudioFrameCount(nativeFormat.sampleRate * 60)
                    let savedLength = buffer.frameLength
                    buffer.frameLength = min(savedLength, maxAnalysisFrames)
                    bpm = BPMAnalyzer.analyze(buffer: buffer)
                    buffer.frameLength = savedLength   // restore for waveform / seeking
                }

                DispatchQueue.main.async {
                    self.audioFile   = file
                    self.audioBuffer = buffer
                    self.sampleRate  = nativeFormat.sampleRate
                    self.duration    = fileDuration
                    self.detectedBPM = bpm
                    self.bufferRMSLevel = self.calculateRMS(buffer: buffer)
                    self.isLoading   = false
                }
            } catch {
                DispatchQueue.main.async {
                    self.fileName  = "No file loaded"
                    self.isLoading = false
                }
            }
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
                self.isBeatMatchEnabled = false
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

    // MARK: - Beat-match rate
    func applyTimePitchRate(_ rate: Float) {
        timePitchNode.rate = rate
    }
}

private extension Double {
    func clamped(to range: ClosedRange<Double>) -> Double {
        min(max(self, range.lowerBound), range.upperBound)
    }
}
