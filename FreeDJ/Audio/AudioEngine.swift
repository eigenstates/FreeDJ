import Foundation

#if !os(iOS)
// On macOS, these are defined locally here. On iOS, they come from canonical files.
struct IndexedAudioFile: Codable, Identifiable {
    let id: String  
    let path: String
    let filename: String
    let duration: TimeInterval?
    var bpm: Double?
    let dateIndexed: Date
    
    var url: URL {
        URL(fileURLWithPath: path)
    }
}

class AudioLibraryIndex: ObservableObject {
    @Published var files: [IndexedAudioFile] = []
    @Published var isLoaded = false
    
    private var indexURL: URL {
        let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("FreeDJ", isDirectory: true)
        try? FileManager.default.createDirectory(at: appSupport, withIntermediateDirectories: true)
        return appSupport.appendingPathComponent("AudioIndex.json")
    }
    
    init() {
        load()
    }
    
    func load() {
        guard FileManager.default.fileExists(atPath: indexURL.path) else {
            isLoaded = true
            return
        }
        
        do {
            let data = try Data(contentsOf: indexURL)
            let decoder = JSONDecoder()
            self.files = try decoder.decode([IndexedAudioFile].self, from: data)
            self.isLoaded = true
        } catch {
            print("Error loading index: \(error)")
            isLoaded = true
        }
    }
    
    func save() {
        do {
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            let data = try encoder.encode(files)
            try data.write(to: indexURL, options: [.atomic])
        } catch {
            print("Error saving index: \(error)")
        }
    }
    
    func search(_ query: String) -> [IndexedAudioFile] {
        guard !query.isEmpty else { return files }
        let lowercased = query.lowercased()
        return files.filter { $0.filename.lowercased().contains(lowercased) }
            .sorted { $0.filename.lowercased() < $1.filename.lowercased() }
    }
    
    func update(with files: [IndexedAudioFile]) {
        self.files = files
        save()
    }
    
    func clear() {
        files = []
        try? FileManager.default.removeItem(at: indexURL)
    }
}

private struct IndexWrapper: Codable {
    let files: [IndexedAudioFile]
    
    enum CodingKeys: String, CodingKey {
        case files = "file"
    }
    
    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(files, forKey: .files)
    }
    
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        files = try container.decode([IndexedAudioFile].self, forKey: .files)
    }
    
    init(files: [IndexedAudioFile]) {
        self.files = files
    }
}

class AudioLibraryIndexer: NSObject, ObservableObject {
    @Published var isIndexing = false
    @Published var currentFile = ""
    @Published var progress: Double = 0
    @Published var totalFiles: Int = 0
    @Published var indexedFiles: Int = 0

    private let audioExts = Set(["mp3", "wav", "aiff", "aif", "flac", "aac", "m4a", "ape"])

    /// Indexes audio files under `rootURL`.
    /// - Parameter existing: Previously indexed files — already-known paths are skipped.
    func startIndexing(from rootURL: URL, existing: [IndexedAudioFile] = [], completion: @escaping ([IndexedAudioFile]) -> Void) {
        isIndexing = true
        progress = 0
        totalFiles = 0
        indexedFiles = 0
        currentFile = ""

        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            guard let self = self else { return }

            // Step 1: Find all audio files on disk
            var foundFiles: [URL] = []
            self.collectAudioFiles(from: rootURL, into: &foundFiles)

            // Step 2: Skip already-indexed files
            let existingByPath = Dictionary(uniqueKeysWithValues: existing.map { ($0.path, $0) })
            let newFiles = foundFiles.filter { existingByPath[$0.path] == nil }
            let retained = foundFiles.compactMap { existingByPath[$0.path] }

            DispatchQueue.main.async {
                self.totalFiles = newFiles.count
            }

            // Step 3: Index new files in parallel
            let lock = NSLock()
            var newIndexed: [IndexedAudioFile] = []
            var processedCount = 0

            DispatchQueue.concurrentPerform(iterations: newFiles.count) { idx in
                let fileURL = newFiles[idx]

                DispatchQueue.main.async {
                    self.currentFile = fileURL.lastPathComponent
                }

                if let indexed = self.indexFile(fileURL) {
                    lock.lock()
                    newIndexed.append(indexed)
                    processedCount += 1
                    let done = processedCount
                    lock.unlock()

                    DispatchQueue.main.async {
                        self.indexedFiles = done
                        self.progress = Double(done) / Double(max(1, newFiles.count))
                    }
                }
            }

            let combined = retained + newIndexed

            DispatchQueue.main.async {
                self.isIndexing = false
                self.progress = 1.0
                completion(combined)
            }
        }
    }

    private func collectAudioFiles(from url: URL, into files: inout [URL]) {
        guard let enumerator = FileManager.default.enumerator(
            at: url,
            includingPropertiesForKeys: [.isDirectoryKey],
            options: [.skipsHiddenFiles, .skipsPackageDescendants]
        ) else { return }

        for case let fileURL as URL in enumerator {
            let ext = fileURL.pathExtension.lowercased()
            if audioExts.contains(ext) {
                files.append(fileURL)
            }
        }
    }

    private func indexFile(_ url: URL) -> IndexedAudioFile? {
        guard let duration = getAudioDuration(url) else { return nil }
        let bpm = getAudioBPM(url)
        return IndexedAudioFile(
            id: url.path,
            path: url.path,
            filename: url.deletingPathExtension().lastPathComponent,
            duration: duration,
            bpm: bpm,
            dateIndexed: Date()
        )
    }

    private func getAudioDuration(_ url: URL) -> TimeInterval? {
        do {
            let audioFile = try AVAudioFile(forReading: url)
            return Double(audioFile.length) / audioFile.processingFormat.sampleRate
        } catch {
            return nil
        }
    }

    private func getAudioBPM(_ url: URL) -> Double? {
        // Fast path: read BPM from embedded metadata (ID3 / iTunes tags)
        if let bpm = getBPMFromMetadata(url) { return bpm }

        // Slow path: audio analysis — read 30 s from 20% into the track
        do {
            let audioFile = try AVAudioFile(forReading: url)
            let sampleRate = audioFile.processingFormat.sampleRate
            let totalFrames = audioFile.length
            let chunkFrames = AVAudioFrameCount(min(AVAudioFramePosition(sampleRate * 30), totalFrames))
            let startFrame = min(AVAudioFramePosition(Double(totalFrames) * 0.20),
                                 totalFrames - AVAudioFramePosition(chunkFrames))
            audioFile.framePosition = max(0, startFrame)

            guard let buffer = AVAudioPCMBuffer(pcmFormat: audioFile.processingFormat,
                                                frameCapacity: chunkFrames) else { return nil }
            try audioFile.read(into: buffer, frameCount: chunkFrames)
            return BPMAnalyzer.analyze(buffer: buffer)
        } catch {
            return nil
        }
    }

    /// Reads BPM from embedded tags without decoding audio data.
    private func getBPMFromMetadata(_ url: URL) -> Double? {
        let asset = AVURLAsset(url: url, options: [AVURLAssetPreferPreciseDurationAndTimingKey: false])

        // iTunes / M4A tag
        let iTunesItems = AVMetadataItem.metadataItems(
            from: asset.metadata,
            withKey: AVMetadataKey.iTunesMetadataKeyBeatsPerMin,
            keySpace: .iTunes
        )
        if let val = iTunesItems.first?.numberValue?.doubleValue, val >= 60, val <= 200 { return val }

        // ID3 TBPM frame
        let id3Items = AVMetadataItem.metadataItems(
            from: asset.metadata,
            withKey: "TBPM",
            keySpace: .id3
        )
        if let str = id3Items.first?.stringValue, let val = Double(str), val >= 60, val <= 200 { return val }

        return nil
    }
}
#endif // !os(iOS)

import AVFoundation
import Combine

final class LowPowerMode: ObservableObject {
    static let shared = LowPowerMode()
    private static let preferenceKey = "FreeDJ.lowPowerMode"

    @Published var manuallyEnabled: Bool {
        didSet {
            UserDefaults.standard.set(manuallyEnabled, forKey: Self.preferenceKey)
            updateActive()
        }
    }
    @Published private(set) var isActive: Bool
    private var powerStateObserver: AnyCancellable?

    private init() {
        let manual = UserDefaults.standard.bool(forKey: Self.preferenceKey)
        manuallyEnabled = manual
        isActive = Self.effective(manual: manual, system: Self.systemEnabled)
        #if os(iOS)
        powerStateObserver = NotificationCenter.default.publisher(for: .NSProcessInfoPowerStateDidChange)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in self?.updateActive() }
        #endif
    }

    static func effective(manual: Bool, system: Bool) -> Bool {
        manual || system
    }

    private static var systemEnabled: Bool {
        #if os(iOS)
        ProcessInfo.processInfo.isLowPowerModeEnabled
        #else
        false
        #endif
    }

    private func updateActive() {
        isActive = Self.effective(manual: manuallyEnabled, system: Self.systemEnabled)
    }
}

final class AudioPeakMeter {
    static let minimumDB: Float = -48
    static let maximumDB: Float = 6
    static let cautionLevel: Float = (-6 - minimumDB) / (maximumDB - minimumDB)
    static let clippingLevel: Float = -minimumDB / (maximumDB - minimumDB)

    private let accumulator = FreeDJPeakAccumulatorCreate()
    private var displayedLevel: Float = 0
    private var clippingHold: TimeInterval = 0

    deinit { FreeDJPeakAccumulatorDestroy(accumulator) }

    func store(_ buffer: AVAudioPCMBuffer) {
        guard let data = buffer.floatChannelData else { return }
        var peak: Float = 0
        for channel in 0..<Int(buffer.format.channelCount) {
            for frame in 0..<Int(buffer.frameLength) {
                peak = max(peak, abs(data[channel][frame]))
            }
        }
        FreeDJPeakAccumulatorStore(accumulator, peak)
    }

    static func level(forPeak peak: Float) -> Float {
        guard peak > 0 else { return 0 }
        return min(1, max(0, (20 * log10(peak) - minimumDB) / (maximumDB - minimumDB)))
    }

    /// Compress near-silence so the useful -24...-6 dB region has more travel.
    static func displayPosition(forLevel level: Float) -> Float {
        let level = min(1, max(0, level))
        let db = minimumDB + level * (maximumDB - minimumDB)
        if db < -24 {
            return (db - minimumDB) / (-24 - minimumDB) * 0.15
        }
        if db < -6 {
            return 0.15 + (db + 24) / 18 * (cautionLevel - 0.15)
        }
        return level
    }

    /// Instant attack, 24 dB/s release, and a half-second full-scale indication.
    func readLevel(elapsed: TimeInterval) -> Float {
        let peak = FreeDJPeakAccumulatorTake(accumulator)
        clippingHold = peak >= 1 ? 0.5 : max(0, clippingHold - elapsed)
        let measured = Self.level(forPeak: peak)
        let target = clippingHold > 0 ? max(measured, Self.clippingLevel) : measured
        displayedLevel = max(target, displayedLevel - Float(elapsed) * 24 / (Self.maximumDB - Self.minimumDB))
        return displayedLevel
    }

    func reset() {
        _ = FreeDJPeakAccumulatorTake(accumulator)
        displayedLevel = 0
        clippingHold = 0
    }
}

/// Wraps AVAudioEngine and owns both DeckControllers plus master/cue buses.
final class AudioEngine: ObservableObject {

    // MARK: - Public deck controllers
    let deckA: DeckController
    let deckB: DeckController

    // MARK: - Private engine
    private let engine = AVAudioEngine()
    private let mainMixer: AVAudioMixerNode

    /// Cue monitoring engine — drives a separate output (headphones).
    let cueOutput = CueOutputEngine()

    // MARK: - Real-time output levels (0-1 normalized)
    @Published var outputLevelA: Float = 0
    @Published var outputLevelB: Float = 0
    @Published var outputLevelMaster: Float = 0

    private let meterA = AudioPeakMeter()
    private let meterB = AudioPeakMeter()
    private let masterMeter = AudioPeakMeter()
    private var meterTimer: AnyCancellable?
    private var lastMeterUpdate: TimeInterval?
    private var meterStateSubscription: AnyCancellable?

    // MARK: - Master volume (0‑1)
    @Published var masterVolume: Float = 0.8 {
        didSet { mainMixer.outputVolume = masterVolume }
    }

    // MARK: - Crossfader (−1 = A only, 0 = equal, +1 = B only)
    @Published var crossfader: Float = 0.0 {
        didSet { applyCrossfade() }
    }

    // MARK: - Init
    init() {
        mainMixer = engine.mainMixerNode

        deckA = DeckController(id: .a)
        deckB = DeckController(id: .b)

        deckA.audioEngine = engine
        deckB.audioEngine = engine

        buildGraph()
        startEngine()
        applyCrossfade()
    }

    private func setupMetering() {
        // Measure the actual post-fader signal, before crossfade/cue and master gain.
        deckA.faderNode.installTap(onBus: 0, bufferSize: 1024, format: nil) { [meterA] buf, _ in
            meterA.store(buf)
        }
        deckB.faderNode.installTap(onBus: 0, bufferSize: 1024, format: nil) { [meterB] buf, _ in
            meterB.store(buf)
        }
        mainMixer.installTap(onBus: 0, bufferSize: 1024, format: nil) { [masterMeter] buf, _ in
            masterMeter.store(buf)
        }

        meterStateSubscription = Publishers.CombineLatest3(
            deckA.$isPlaying.removeDuplicates(),
            deckB.$isPlaying.removeDuplicates(),
            LowPowerMode.shared.$isActive.removeDuplicates()
        )
        .receive(on: DispatchQueue.main)
        .sink { [weak self] playingA, playingB, lowPower in
            self?.configureMeterTimer(playing: playingA || playingB, lowPower: lowPower)
        }
    }

    private func configureMeterTimer(playing: Bool, lowPower: Bool) {
        meterTimer?.cancel()
        meterTimer = nil
        lastMeterUpdate = nil
        guard playing else {
            meterA.reset()
            meterB.reset()
            masterMeter.reset()
            deckA.outputLevel = 0
            deckB.outputLevel = 0
            outputLevelA = 0
            outputLevelB = 0
            outputLevelMaster = 0
            return
        }
        meterTimer = Timer.publish(every: lowPower ? 0.1 : 1.0 / 30.0, on: .main, in: .common)
            .autoconnect()
            .sink { [weak self] _ in self?.flushMeterLevels() }
    }

    private func flushMeterLevels() {
        let now = ProcessInfo.processInfo.systemUptime
        let elapsed = lastMeterUpdate.map { now - $0 } ?? 1.0 / 30.0
        lastMeterUpdate = now
        deckA.outputLevel = meterA.readLevel(elapsed: elapsed)
        outputLevelA = deckA.outputLevel

        deckB.outputLevel = meterB.readLevel(elapsed: elapsed)
        outputLevelB = deckB.outputLevel

        outputLevelMaster = masterMeter.readLevel(elapsed: elapsed)
    }

    // MARK: - Graph construction
    private func buildGraph() {
        let format = engine.mainMixerNode.outputFormat(forBus: 0)

        for node in deckA.nodes + deckB.nodes {
            engine.attach(node)
        }

        Self.connectChain(deckA, in: engine, to: mainMixer, format: format)
        Self.connectChain(deckB, in: engine, to: mainMixer, format: format)

        engine.mainMixerNode.outputVolume = masterVolume
    }

    static func connectChain(_ deck: DeckController, in engine: AVAudioEngine,
                             to mainMixer: AVAudioMixerNode, format: AVAudioFormat) {
        engine.connect(deck.playerNode,    to: deck.timePitchNode, format: format)
        engine.connect(deck.timePitchNode, to: deck.eqNode,        format: format)
        engine.connect(deck.eqNode,        to: deck.faderNode,     format: format)
        engine.connect(deck.faderNode,     to: deck.mixerNode,     format: format)
        engine.connect(deck.mixerNode,     to: mainMixer,          format: format)
        deck.faderNode.outputVolume = deck.volume
    }

    /// Silences the deck from the main mix when CUE is active (via applyCrossfade)
    /// and starts/stops headphone monitoring. The audio graph is never modified,
    /// so the main mix is glitch-free when CUE is toggled.
    func updateCueRouting(for deck: DeckController) {
        applyCrossfade()  // re-evaluates each deck's outputVolume with current CUE state
        if deck.isCueActive {
            cueOutput.startCue(for: deck)
        } else {
            cueOutput.stopCue(for: deck)
        }
    }

    // MARK: - Engine start
    private func startEngine() {
#if os(iOS)
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.playback, options: [.allowBluetooth, .allowAirPlay])
        try? session.setActive(true)

        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handleRouteChange(_:)),
            name: AVAudioSession.routeChangeNotification,
            object: nil
        )
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handleInterruption(_:)),
            name: AVAudioSession.interruptionNotification,
            object: nil
        )
#endif
        
        do {
            try engine.start()

            // On macOS, mainMixerNode is NOT automatically connected to outputNode
            // Accessing engine.mainMixerNode in buildGraph() already triggers
            // the automatic mainMixerNode→outputNode connection on all platforms.
            // Manually re-connecting here causes an AVAudioEngine exception on
            // Bluetooth/non-default devices, so we no longer do it explicitly.

            setupMetering()

            #if os(macOS)
            // Restore the user's previously chosen cue output device
            cueOutput.restoreSavedDevice()
            #endif
        } catch {
            print("FreeDJ: AudioEngine failed to start: \(error)")
        }
    }

    // MARK: - Crossfade (equal-power)
    private func applyCrossfade() {
        let x = crossfader  // −1…+1
        let gainA = cos(Float((x + 1) / 2) * .pi / 2)
        let gainB = cos(Float((1 - x) / 2) * .pi / 2)
        // A CUE-active deck is silenced from the main mix (outputVolume = 0).
        // The audio graph is never disconnected, so no skips or rendering gaps occur.
        deckA.mixerNode.outputVolume = deckA.isCueActive ? 0 : gainA
        deckB.mixerNode.outputVolume = deckB.isCueActive ? 0 : gainB
    }

    // MARK: - iOS audio session events
#if os(iOS)
    @objc private func handleRouteChange(_ notification: Notification) {
        // CueOutputEngine observes route changes independently via its own observer.
        // Main engine restarts if the session was interrupted.
        if !engine.isRunning { try? engine.start() }
    }

    @objc private func handleInterruption(_ notification: Notification) {
        guard let info = notification.userInfo,
              let typeValue = info[AVAudioSessionInterruptionTypeKey] as? UInt,
              let type = AVAudioSession.InterruptionType(rawValue: typeValue) else { return }
        if type == .began {
            deckA.pause()
            deckB.pause()
        } else {
            try? engine.start()
        }
    }
#endif
}
