import Foundation

#if !os(iOS)
// On macOS, these are defined locally here. On iOS, they come from canonical files.
struct IndexedAudioFile: Codable, Identifiable {
    let id: String  
    let path: String
    let filename: String
    let duration: TimeInterval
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

/// Wraps AVAudioEngine and owns both DeckControllers plus master/cue buses.
final class AudioEngine: ObservableObject {

    // MARK: - Public deck controllers
    let deckA: DeckController
    let deckB: DeckController

    // MARK: - Private engine
    private let engine = AVAudioEngine()
    private let mainMixer: AVAudioMixerNode
    private let cueMixer = AVAudioMixerNode()

    // MARK: - Real-time output levels (0-1 normalized)
    @Published var outputLevelA: Float = 0
    @Published var outputLevelB: Float = 0
    @Published var outputLevelMaster: Float = 0

    private var levelABuffers: [Float] = []
    private var levelBBuffers: [Float] = []
    private var levelMasterBuffers: [Float] = []
    private let levelLock = NSLock()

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
        // NOTE: Audio taps on macOS are problematic during initialization.
        // Real-time metering will be implemented differently in the future.
    }

    private func setupMetering() {
        // Pass nil format so each tap uses the node's native format — avoids
        // kAudioUnitErr_FormatNotSupported (-10865) from format mismatches.
        deckA.mixerNode.installTap(onBus: 0, bufferSize: 4096, format: nil) { [weak self] buffer, _ in
            self?.measureLevel(buffer: buffer, levelType: .deckA)
        }
        deckB.mixerNode.installTap(onBus: 0, bufferSize: 4096, format: nil) { [weak self] buffer, _ in
            self?.measureLevel(buffer: buffer, levelType: .deckB)
        }
        mainMixer.installTap(onBus: 0, bufferSize: 4096, format: nil) { [weak self] buffer, _ in
            self?.measureLevel(buffer: buffer, levelType: .master)
        }
    }

    // Called from measureLevel to feed each deck's outputLevel
    private func updateDeckLevel(_ level: Float, deck: DeckController) {
        DispatchQueue.main.async { deck.outputLevel = level }
    }

    private enum LevelType { case deckA, deckB, master }

    private func measureLevel(buffer: AVAudioPCMBuffer, levelType: LevelType) {
        guard let floatData = buffer.floatChannelData else { return }
        let channels = Int(buffer.format.channelCount)
        let frames = Int(buffer.frameLength)
        guard channels > 0, frames > 0 else { return }

        var sumSquares: Float = 0
        for ch in 0..<channels {
            for f in 0..<frames {
                let sample = floatData[ch][f]
                sumSquares += sample * sample
            }
        }

        let rms = sqrt(sumSquares / Float(channels * frames))
        let level = min(1.0, rms * 2.0)  // Scale RMS to 0-1 range (clipping at 1.0)

        levelLock.lock()
        defer { levelLock.unlock() }

        switch levelType {
        case .deckA:
            levelABuffers.append(level)
            if levelABuffers.count >= 3 {
                let average = levelABuffers.reduce(0, +) / Float(levelABuffers.count)
                DispatchQueue.main.async { self.outputLevelA = average }
                updateDeckLevel(average, deck: deckA)
                levelABuffers.removeAll()
            }
        case .deckB:
            levelBBuffers.append(level)
            if levelBBuffers.count >= 3 {
                let average = levelBBuffers.reduce(0, +) / Float(levelBBuffers.count)
                DispatchQueue.main.async { self.outputLevelB = average }
                updateDeckLevel(average, deck: deckB)
                levelBBuffers.removeAll()
            }
        case .master:
            levelMasterBuffers.append(level)
            if levelMasterBuffers.count >= 3 {
                let average = levelMasterBuffers.reduce(0, +) / Float(levelMasterBuffers.count)
                DispatchQueue.main.async { self.outputLevelMaster = average }
                levelMasterBuffers.removeAll()
            }
        }
    }

    // MARK: - Graph construction
    private func buildGraph() {
        let format = engine.mainMixerNode.outputFormat(forBus: 0)

        for node in deckA.nodes + deckB.nodes + [cueMixer] {
            engine.attach(node)
        }

        connectChain(deckA, format: format)
        connectChain(deckB, format: format)

        // Route cueMixer into mainMixer so cue audio is audible on the main output.
        // TODO: Replace with proper per-platform multi-output routing (see updateCueRouting).
        engine.connect(cueMixer, to: mainMixer, format: format)

        // NOTE: Do NOT connect mainMixerNode→outputNode here on macOS.
        // The output format isn't finalised until after engine.start().
        // On iOS, AVAudioEngine wires mainMixerNode→outputNode automatically.

        engine.mainMixerNode.outputVolume = masterVolume
    }

    private func connectChain(_ deck: DeckController, format: AVAudioFormat) {
        engine.connect(deck.playerNode,    to: deck.timePitchNode, format: format)
        engine.connect(deck.timePitchNode, to: deck.eqNode,        format: format)
        engine.connect(deck.eqNode,        to: deck.mixerNode,     format: format)
        engine.connect(deck.mixerNode,     to: mainMixer,          format: format)
    }

    /// Re-routes a deck's mixer output to the cue bus when cue is active,
    /// and back to main when deactivated.
    ///
    /// TODO: Implement proper per-platform cue monitoring:
    ///
    /// iOS:
    ///   Use AVAudioSession category `.multiRoute` to simultaneously output
    ///   the main mix to the built-in speaker and the cue mix to headphones.
    ///   Listen for `AVAudioSession.routeChangeNotification` to detect when
    ///   headphones are plugged/unplugged and re-route accordingly.
    ///   Reference: AVAudioSession.setCategory(.multiRoute, options: [])
    ///
    /// macOS:
    ///   Enumerate CoreAudio devices via AudioObjectGetPropertyData with
    ///   kAudioHardwarePropertyDevices to find the headphone output device.
    ///   Create a second AVAudioEngine instance targeting that device UID
    ///   (set via AVAudioOutputNode), or build a CoreAudio aggregate device
    ///   that combines speakers + headphones into a single multi-channel output.
    ///   Let the user select which device is "headphones" in Settings.
    ///
    /// For now, cueMixer feeds into mainMixer so cue audio is audible on
    /// the main output rather than silently dropped.
    func updateCueRouting(for deck: DeckController) {
        let outputFormat = engine.outputNode.outputFormat(forBus: 0)
        engine.disconnectNodeOutput(deck.mixerNode)
        if deck.isCueActive {
            engine.connect(deck.mixerNode, to: cueMixer,   format: outputFormat)
        } else {
            engine.connect(deck.mixerNode, to: mainMixer,  format: outputFormat)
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
            // (unlike iOS), so we must do it explicitly after start() using the
            // correct hardware format.
            #if os(macOS)
            let outputFormat = engine.outputNode.outputFormat(forBus: 0)
            engine.connect(engine.mainMixerNode, to: engine.outputNode, format: outputFormat)
            #endif

            setupMetering()
        } catch {
            print("FreeDJ: AudioEngine failed to start: \(error)")
        }
    }

    // MARK: - Crossfade (equal-power)
    private func applyCrossfade() {
        let x = crossfader  // −1…+1
        let gainA = cos(Float((x + 1) / 2) * .pi / 2)
        let gainB = cos(Float((1 - x) / 2) * .pi / 2)
        deckA.mixerNode.outputVolume = gainA
        deckB.mixerNode.outputVolume = gainB
    }

    // MARK: - iOS audio session events
#if os(iOS)
    @objc private func handleRouteChange(_ notification: Notification) {
        // Headphones plugged/unplugged: rebuild cue routing
        updateCueRouting(for: deckA)
        updateCueRouting(for: deckB)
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
