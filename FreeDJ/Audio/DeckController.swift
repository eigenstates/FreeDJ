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

    // MARK: - Internal
    private var audioFile: AVAudioFile?
    var audioBuffer: AVAudioPCMBuffer?
    private var startSampleTime: AVAudioFramePosition = 0
    var pausedPosition: AVAudioFramePosition = 0
    var sampleRate: Double = 44100

    /// Callbacks set by AudioEngine
    var onCueChanged: ((DeckController) -> Void)?
    var onBeatMatchChanged: ((DeckController) -> Void)?

    // MARK: - Init
    init(id: DeckID) {
        self.id = id
        configureEQ()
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
    func load(url: URL) {
        pause()
        pausedPosition = 0
        currentPosition = 0

        do {
            let file = try AVAudioFile(forReading: url)
            let format = file.processingFormat
            let frameCount = AVAudioFrameCount(file.length)
            guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frameCount) else { return }
            try file.read(into: buffer)

            self.audioFile    = file
            self.audioBuffer  = buffer
            self.sampleRate   = format.sampleRate
            self.duration     = Double(file.length) / sampleRate
            self.fileName     = url.lastPathComponent

            // Async BPM detection
            Task.detached(priority: .userInitiated) { [weak self] in
                guard let self else { return }
                let bpm = BPMAnalyzer.analyze(buffer: buffer)
                await MainActor.run { self.detectedBPM = bpm }
            }
        } catch {
            print("FreeDJ: Failed to load \(url): \(error)")
        }
    }

    // MARK: - Transport
    func play() {
        guard let buffer = audioBuffer, let file = audioFile else { return }
        playerNode.stop()

        let offset = AVAudioFramePosition(pausedPosition)
        let frameCount = AVAudioFrameCount(Int(buffer.frameLength) - Int(offset))
        guard frameCount > 0 else { return }

        playerNode.scheduleSegment(
            file,
            startingFrame: offset,
            frameCount: frameCount,
            at: nil,
            completionCallbackType: .dataPlayedBack
        ) { [weak self] _ in
            DispatchQueue.main.async {
                self?.isPlaying = false
                self?.pausedPosition = 0
                self?.currentPosition = 0
                self?.isBeatMatchEnabled = false   // auto-disable beat match when finished
            }
        }

        playerNode.play()
        isPlaying = true
    }

    func pause() {
        guard isPlaying else { return }
        // Capture current frame position before stopping
        if let nodeTime = playerNode.lastRenderTime,
           let playerTime = playerNode.playerTime(forNodeTime: nodeTime) {
            pausedPosition = pausedPosition + playerTime.sampleTime
        }
        playerNode.stop()
        isPlaying = false
    }

    func togglePlayPause() {
        isPlaying ? pause() : play()
    }

    func seekTo(fraction: Double) {
        guard let buffer = audioBuffer else { return }
        let wasPlaying = isPlaying
        if wasPlaying { playerNode.stop(); isPlaying = false }
        pausedPosition = AVAudioFramePosition(Double(buffer.frameLength) * fraction.clamped(to: 0...1))
        currentPosition = fraction * duration
        if wasPlaying { play() }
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
