import Foundation
import Combine

// MARK: - Mapping types

enum MappingSource: Hashable, Codable {
    case key(String)             // keyboard key character
    case midiCC(channel: Int, cc: Int)
    case midiNote(channel: Int, note: Int)
    case midiTransport(type: MIDITransportType)
}

enum MIDITransportType: String, Codable { case start, stop, cont }

enum ControlType {
    case continuous  // 0-127 value mapping (faders, knobs, sliders)
    case toggle      // Binary on/off (buttons, switches)
}

enum ControlTarget: String, Codable, CaseIterable {
    // Continuous controls (map 0-127 CC values directly)
    case deckAVolume, deckAPan, deckAHigh, deckAMid, deckALow
    case deckBVolume, deckBPan, deckBHigh, deckBMid, deckBLow
    case crossfader
    case masterVolume
    case fileBrowserScroll
    
    // Toggle controls (binary on/off)
    case deckAPlayPause, deckACue, deckARewind
    case deckBPlayPause, deckBCue, deckBRewind
    case openFileBrowserA, openFileBrowserB, fileBrowserEnter, fileBrowserBack

    var displayName: String {
        switch self {
        case .deckAVolume:       return "Deck A — Volume (0-127)"
        case .deckAPan:          return "Deck A — Pan (0-127)"
        case .deckAHigh:         return "Deck A — High EQ (0-127)"
        case .deckAMid:          return "Deck A — Mid EQ (0-127)"
        case .deckALow:          return "Deck A — Low EQ (0-127)"
        case .deckBVolume:       return "Deck B — Volume (0-127)"
        case .deckBPan:          return "Deck B — Pan (0-127)"
        case .deckBHigh:         return "Deck B — High EQ (0-127)"
        case .deckBMid:          return "Deck B — Mid EQ (0-127)"
        case .deckBLow:          return "Deck B — Low EQ (0-127)"
        case .crossfader:        return "Crossfader (0-127)"
        case .masterVolume:      return "Master Volume (0-127)"
        case .fileBrowserScroll: return "File Browser — Scroll (0-127)"
        case .deckAPlayPause:    return "Deck A — Play/Pause (toggle)"
        case .deckACue:          return "Deck A — Cue (toggle)"
        case .deckARewind:       return "Deck A — Rewind (toggle)"
        case .deckBPlayPause:    return "Deck B — Play/Pause (toggle)"
        case .deckBCue:          return "Deck B — Cue (toggle)"
        case .deckBRewind:       return "Deck B — Rewind (toggle)"
        case .openFileBrowserA:  return "File Browser — Open for Deck A (toggle)"
        case .openFileBrowserB:  return "File Browser — Open for Deck B (toggle)"
        case .fileBrowserEnter:  return "File Browser — Select/Enter (toggle)"
        case .fileBrowserBack:   return "File Browser — Back/Close (toggle)"
        }
    }

    var controlType: ControlType {
        switch self {
        case .deckAVolume, .deckBVolume, .deckAPan, .deckBPan,
             .deckAHigh, .deckAMid, .deckALow,
             .deckBHigh, .deckBMid, .deckBLow,
             .crossfader, .masterVolume, .fileBrowserScroll:
            return .continuous
        case .deckAPlayPause, .deckBPlayPause, .deckACue, .deckBCue,
             .deckARewind, .deckBRewind, .openFileBrowserA, .openFileBrowserB,
             .fileBrowserEnter, .fileBrowserBack:
            return .toggle
        }
    }
}

// MARK: - ControlMapper

final class ControlMapper: ObservableObject {

    private var map: [MappingSource: ControlTarget] = [:]
    
    // MARK: - MIDI Monitor Properties
    @Published var lastMIDIReceived: (cc: Int, channel: Int, value: Int, target: String)? = nil
    @Published var midiMappings: [(source: String, target: String)] = []
    
    private let persistURL: URL = {
        let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        let dir = support.appendingPathComponent("FreeDJ", isDirectory: true)
        do {
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true, attributes: nil)
            print("📁 Created FreeDJ support directory: \(dir.path)")
        } catch {
            print("❌ Failed to create FreeDJ directory: \(error)")
        }
        return dir.appendingPathComponent("mappings.json")
    }()

    init() {
        NSLog("🔧 ControlMapper initializing...")
        let logFile = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
            .appendingPathComponent("FreeDJ", isDirectory: true)
            .appendingPathComponent("debug.log")
        
        let now = Date().formatted(date: .abbreviated, time: .standard)
        var logContent = (try? String(contentsOf: logFile, encoding: .utf8)) ?? ""
        logContent += "\n\n=== ControlMapper.init() - \(now) ===\n"
        
        // Write a proof-of-concept file to verify this code runs
        let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        let dir = support.appendingPathComponent("FreeDJ", isDirectory: true)
        let proofFile = dir.appendingPathComponent(".initialized")
        try? "ControlMapper initialized at \(Date())".write(to: proofFile, atomically: true, encoding: .utf8)
        
        applyDefaults()
        logContent += "✓ Applied default keyboard mappings: \(map.count) entries\n"
        NSLog("✓ Applied default keyboard mappings: %d entries", map.count)
        
        if let loaded = loadAndMerge() {
            // Merge loaded mappings, but keep any new defaults
            for (source, target) in loaded {
                map[source] = target
            }
            logContent += "✓ Merged loaded MIDI mappings: +\(loaded.count) entries\n"
            NSLog("✓ Merged loaded MIDI mappings: +%d entries", loaded.count)
            
            // DEBUG: Log all MIDI mappings that were loaded
            let midiMappingsLoaded = loaded.filter { source, _ in
                if case .midiCC = source { return true }
                return false
            }
            logContent += "🔍 DEBUG: Loaded \(midiMappingsLoaded.count) MIDI CC mappings\n"
            for (source, target) in midiMappingsLoaded {
                if case .midiCC(let channel, let cc) = source {
                    logContent += "  → CC#\(cc) Ch\(channel) = \(target.rawValue)\n"
                }
            }
        } else {
            logContent += "ℹ️  No saved MIDI mappings found, using defaults only\n"
            NSLog("ℹ️  No saved MIDI mappings found, using defaults only")
        }
        logContent += "📊 Total mappings in map: \(map.count)\n"
        NSLog("📊 Total mappings: %d", map.count)
        
        // DEBUG: Log all MIDI mappings in the final map
        let allMidiInMap = map.filter { source, _ in
            if case .midiCC = source { return true }
            return false
        }
        logContent += "🔍 DEBUG: Final map has \(allMidiInMap.count) MIDI CC entries\n"
        
        // Ensure the full merged state is saved to disk
        save()
        
        // Write debug log to file
        try? logContent.write(to: logFile, atomically: true, encoding: .utf8)
        refreshMIDIMappings()
    }
    
    private func refreshMIDIMappings() {
        midiMappings = map.compactMap { source, target in
            if case .midiCC(let channel, let cc) = source {
                return (source: "CC#\(cc) Ch\(channel)", target: target.displayName)
            }
            return nil
        }.sorted { $0.source < $1.source }
    }
    
    @discardableResult
    private func loadAndMerge() -> [MappingSource: ControlTarget]? {
        guard let data = try? Data(contentsOf: persistURL) else {
            NSLog("ℹ️  Mappings file not found at: %@", persistURL.path)
            return nil
        }
        struct Entry: Codable { var source: MappingSource; var target: ControlTarget }
        guard let entries = try? JSONDecoder().decode([Entry].self, from: data) else {
            NSLog("❌ Failed to decode mappings JSON")
            return nil
        }
        NSLog("✓ Loaded %d mappings from %@", entries.count, persistURL.path)
        return Dictionary(uniqueKeysWithValues: entries.map { ($0.source, $0.target) })
    }

    // MARK: - Default mappings
    private func applyDefaults() {
        map = [
            // Deck A - keyboard up/down keys will be handled via repeated calls for continuous feel
            .key("q"): .deckAVolume,
            .key("a"): .deckAVolume,
            .key("t"): .deckAPan,
            .key("g"): .deckAPan,
            .key("w"): .deckAHigh,
            .key("s"): .deckAHigh,
            .key("e"): .deckAMid,
            .key("d"): .deckAMid,
            .key("r"): .deckALow,
            .key("f"): .deckALow,
            .key("z"): .deckARewind,
            .key("x"): .deckAPlayPause,
            .key("c"): .deckACue,
            
            // Deck B
            .key("u"): .deckBVolume,
            .key("j"): .deckBVolume,
            .key("["): .deckBPan,
            .key("'"): .deckBPan,
            .key("i"): .deckBHigh,
            .key("k"): .deckBHigh,
            .key("o"): .deckBMid,
            .key("l"): .deckBMid,
            .key("p"): .deckBLow,
            .key(";"): .deckBLow,
            .key("m"): .deckBRewind,
            .key(","): .deckBPlayPause,
            .key("."): .deckBCue,
            
            // Crossfader
            .key("v"): .crossfader,
            .key("b"): .crossfader,
            
            // File Browser
            .key("1"): .fileBrowserScroll,
            .key("0"): .fileBrowserScroll,
            .key("8"): .fileBrowserBack,
        ]
        // DON'T save here - we'll load MIDI mappings next and then save the merged state
    }

    // MARK: - Dispatch (Keyboard & Legacy)
    func handle(source: MappingSource, deckA: DeckController, deckB: DeckController,
                crossfader: inout Float, onFileBrowserBack: @escaping () -> Void = {},
                openBrowserA: @escaping () -> Void = {}, 
                openBrowserB: @escaping () -> Void = {}, step: Float = 0.05) {
        guard let target = map[source] else { return }
        let cfStep = 0.02 as Float
        
        switch target {
        // Deck A - Continuous controls with keyboard step increment
        case .deckAVolume:
            // Direction based on keyboard key (q=up, a=down)
            if case .key(let key) = source, key == "q" {
                deckA.volume = min(1, deckA.volume + step)
            } else {
                deckA.volume = max(0, deckA.volume - step)
            }
        case .deckAPan:
            if case .key(let key) = source, key == "t" {
                deckA.pan = max(-1, deckA.pan - step)
            } else {
                deckA.pan = min(1, deckA.pan + step)
            }
        case .deckAHigh:
            if case .key(let key) = source, key == "w" {
                deckA.eqHigh = min(12, deckA.eqHigh + step)
            } else {
                deckA.eqHigh = max(-12, deckA.eqHigh - step)
            }
        case .deckAMid:
            if case .key(let key) = source, key == "e" {
                deckA.eqMid = min(12, deckA.eqMid + step)
            } else {
                deckA.eqMid = max(-12, deckA.eqMid - step)
            }
        case .deckALow:
            if case .key(let key) = source, key == "r" {
                deckA.eqLow = min(12, deckA.eqLow + step)
            } else {
                deckA.eqLow = max(-12, deckA.eqLow - step)
            }
        case .deckARewind:
            deckA.rewindToBeginning()
        case .deckAPlayPause:
            deckA.togglePlayPause()
        case .deckACue:
            deckA.isCueActive.toggle()
            
        // Deck B - Continuous controls with keyboard step increment
        case .deckBVolume:
            if case .key(let key) = source, key == "u" {
                deckB.volume = min(1, deckB.volume + step)
            } else {
                deckB.volume = max(0, deckB.volume - step)
            }
        case .deckBPan:
            if case .key(let key) = source, key == "[" {
                deckB.pan = max(-1, deckB.pan - step)
            } else {
                deckB.pan = min(1, deckB.pan + step)
            }
        case .deckBHigh:
            if case .key(let key) = source, key == "i" {
                deckB.eqHigh = min(12, deckB.eqHigh + step)
            } else {
                deckB.eqHigh = max(-12, deckB.eqHigh - step)
            }
        case .deckBMid:
            if case .key(let key) = source, key == "o" {
                deckB.eqMid = min(12, deckB.eqMid + step)
            } else {
                deckB.eqMid = max(-12, deckB.eqMid - step)
            }
        case .deckBLow:
            if case .key(let key) = source, key == "p" {
                deckB.eqLow = min(12, deckB.eqLow + step)
            } else {
                deckB.eqLow = max(-12, deckB.eqLow - step)
            }
        case .deckBRewind:
            deckB.rewindToBeginning()
        case .deckBPlayPause:
            deckB.togglePlayPause()
        case .deckBCue:
            deckB.isCueActive.toggle()
            
        // Crossfader
        case .crossfader:
            if case .key(let key) = source, key == "v" {
                crossfader = max(-1, crossfader - cfStep)
            } else {
                crossfader = min(1, crossfader + cfStep)
            }
            
        // File Browser & Global
        case .fileBrowserScroll:
            break  // TODO: File browser scroll handling
        case .fileBrowserBack:
            onFileBrowserBack()
        case .openFileBrowserA, .openFileBrowserB, .fileBrowserEnter:
            break  // TODO: File browser open/select/enter operations
        case .masterVolume:
            break  // TODO: Master volume when available
        }
    }

    /// For MIDI CC (0‑127) mapped to a control
    func handleCC(cc: Int, midiChannel: Int, value: Int, deckA: DeckController, deckB: DeckController,
                  crossfader: inout Float, onFileBrowserBack: @escaping () -> Void = {},
                  openBrowserA: @escaping () -> Void = {}, openBrowserB: @escaping () -> Void = {},
                  fileBrowserScroll: @escaping (Int) -> Void = { _ in },
                  fileBrowserSelect: @escaping () -> Void = {}) {
        let source = MappingSource.midiCC(channel: midiChannel, cc: cc)
        
        // Log ALL CC messages to debug dispatch
        if midiChannel == 2 {
            NSLog("📡 handleCC CALLED for CC#%d Ch%d (toggle channel)", cc, midiChannel)
        }
        
        guard let target = map[source] else {
            if midiChannel == 2 {
                NSLog("  ❌ No mapping found for source: %@", "\(source)")
            }
            return
        }
        
        if midiChannel == 2 {
            NSLog("  ✓ Found target: %@", target.displayName)
        }
        
        // Track last MIDI received for UI feedback
        DispatchQueue.main.async {
            self.lastMIDIReceived = (cc: cc, channel: midiChannel, value: value, target: target.displayName)
        }

        let normalised = Float(value) / 127.0
        
        // Handle continuous controls by mapping 0-127 to control range
        if target.controlType == .continuous {
            switch target {
            case .deckAVolume:       deckA.volume   = normalised
            case .deckAPan:          deckA.pan      = normalised * 2 - 1
            case .deckAHigh:         deckA.eqHigh   = normalised * 24 - 12
            case .deckAMid:          deckA.eqMid    = normalised * 24 - 12
            case .deckALow:          deckA.eqLow    = normalised * 24 - 12
            case .deckBVolume:       deckB.volume   = normalised
            case .deckBPan:          deckB.pan      = normalised * 2 - 1
            case .deckBHigh:         deckB.eqHigh   = normalised * 24 - 12
            case .deckBMid:          deckB.eqMid    = normalised * 24 - 12
            case .deckBLow:          deckB.eqLow    = normalised * 24 - 12
            case .crossfader:        crossfader     = normalised * 2 - 1
            case .masterVolume:      break
            case .fileBrowserScroll:
                // Map value 0-127: 0-63=scroll up, 64=center (no scroll), 65-127=scroll down
                if value < 64 {
                    fileBrowserScroll(-1)
                } else if value > 64 {
                    fileBrowserScroll(1)
                }
            default: break
            }
        } else {
            // Handle toggle controls with threshold (> 64 = on)
            let isActive = value > 64
            NSLog("🔘 Toggle CC#%d Ch%d value=%d isActive=%@", cc, midiChannel, value, isActive ? "YES" : "NO")
            guard isActive else { return }
            
            switch target {
            case .deckAPlayPause:    NSLog("  → deckA.togglePlayPause()"); deckA.togglePlayPause()
            case .deckACue:          NSLog("  → deckA.isCueActive.toggle()"); deckA.isCueActive.toggle()
            case .deckARewind:       NSLog("  → deckA.rewindToBeginning()"); deckA.rewindToBeginning()
            case .deckBPlayPause:    NSLog("  → deckB.togglePlayPause()"); deckB.togglePlayPause()
            case .deckBCue:          NSLog("  → deckB.isCueActive.toggle()"); deckB.isCueActive.toggle()
            case .deckBRewind:       NSLog("  → deckB.rewindToBeginning()"); deckB.rewindToBeginning()
            case .openFileBrowserA:  NSLog("  → openBrowserA()"); openBrowserA()
            case .openFileBrowserB:  NSLog("  → openBrowserB()"); openBrowserB()
            case .fileBrowserEnter:  NSLog("  → fileBrowserSelect()"); fileBrowserSelect()
            case .fileBrowserBack:   NSLog("  → onFileBrowserBack()"); onFileBrowserBack()
            default: NSLog("  → (unhandled toggle)")
            }
        }
    }

    // MARK: - Learn mode
    func assign(source: MappingSource, to target: ControlTarget) {
        NSLog("🎛️  ┌─ ASSIGN: START")
        NSLog("🎛️  ├─ Source: %@", "\(source)")
        NSLog("🎛️  ├─ Target: %@", target.displayName)
        
        // Remove any existing binding for this target to avoid duplicates
        let before = map.count
        map = map.filter { $0.value != target }
        let removed = before - map.count
        NSLog("🎛️  ├─ Removed old mappings: %d", removed)
        
        map[source] = target
        NSLog("🎛️  ├─ Added to map: %d total entries", map.count)
        
        save()
        NSLog("🎛️  ├─ Saved to disk")
        
        refreshMIDIMappings()
        NSLog("🎛️  ├─ Refreshed MIDI mappings UI")
        NSLog("🎛️  └─ ASSIGN: COMPLETE ✓")
    }

    func clearMapping(for target: ControlTarget) {
        map = map.filter { $0.value != target }
        save()
        refreshMIDIMappings()
    }

    func currentSource(for target: ControlTarget) -> MappingSource? {
        map.first(where: { $0.value == target })?.key
    }
    
    func findTargetForSource(_ source: MappingSource) -> ControlTarget? {
        map[source]
    }
    
    func removeMapping(source: MappingSource) {
        map.removeValue(forKey: source)
        save()
    }

    func resetToDefaults() {
        map.removeAll()
        applyDefaults()
        save()
        refreshMIDIMappings()
    }

    // MARK: - Persistence
    private func save() {
        struct Entry: Codable { var source: MappingSource; var target: ControlTarget }
        let entries = map.map { Entry(source: $0.key, target: $0.value) }
        if let data = try? JSONEncoder().encode(entries) {
            do {
                // Create atomic backup before saving
                createBackup()
                
                try data.write(to: persistURL, options: .atomic)
                NSLog("💾 Saved %d mappings to %@", entries.count, persistURL.path)
            } catch {
                NSLog("❌ Failed to save mappings: %@", "\(error)")
            }
        }
    }
    
    private func createBackup() {
        let backupDir = persistURL.deletingLastPathComponent().appendingPathComponent("backups", isDirectory: true)
        
        // Create backups directory
        try? FileManager.default.createDirectory(at: backupDir, withIntermediateDirectories: true, attributes: nil)
        
        // Create timestamped backup of current file if it exists
        if FileManager.default.fileExists(atPath: persistURL.path) {
            let timestamp = ISO8601DateFormatter().string(from: Date())
            let backupURL = backupDir.appendingPathComponent("mappings_\(timestamp).json")
            try? FileManager.default.copyItem(at: persistURL, to: backupURL)
        }
        
        // Clean up old backups, keep only last 10
        if let backups = try? FileManager.default.contentsOfDirectory(at: backupDir, includingPropertiesForKeys: [.contentModificationDateKey]) {
            var backupsWithDates: [(url: URL, date: Date)] = []
            for url in backups {
                if let resources = try? url.resourceValues(forKeys: [.contentModificationDateKey]),
                   let date = resources.contentModificationDate {
                    backupsWithDates.append((url: url, date: date))
                }
            }
            
            let sortedBackups = backupsWithDates.sorted { $0.date > $1.date }
            for backup in sortedBackups.dropFirst(10) {
                try? FileManager.default.removeItem(at: backup.url)
            }
        }
    }
}

// MARK: - MIDI Learning Mode

final class MIDILearningMode: ObservableObject {
    
    @Published var isLearning = false
    @Published var currentControlIndex = 0
    @Published var currentControl: ControlTarget?
    @Published var receivedMIDI: String?
    @Published var successCount = 0
    @Published var skipCount = 0
    @Published var showDuplicateWarning = false
    @Published var pendingDuplicateOverwrite: MappingSource?
    
    // Debug tracking - shows all MIDI received
    @Published var debugMIDILog: [String] = []
    @Published var allReceivedCCs: Set<Int> = []  // Track unique CC numbers
    
    private let mapper: ControlMapper
    private let midiManager: MIDIInputManager
    private var allTargets: [ControlTarget] = []
    var controlQueue: [ControlTarget] = []  // Queue for remapped controls
    private var capturedMIDISource: MappingSource?
    private var confirmationPending = false
    
    // File browse controls can have multiple mappings (can map same MIDI to multiple file targets)
        private let multiMappableControls: Set<ControlTarget> = [.openFileBrowserA, .openFileBrowserB, .fileBrowserEnter, .fileBrowserScroll, .fileBrowserBack]
    init(mapper: ControlMapper, midiManager: MIDIInputManager) {
        self.mapper = mapper
        self.midiManager = midiManager
        self.allTargets = ControlTarget.allCases
    }
    
    /// Start learning mode
    func startLearning() {
        isLearning = true
        currentControlIndex = 0
        successCount = 0
        skipCount = 0
        debugMIDILog.removeAll()
        allReceivedCCs.removeAll()
        // Include all 24 controls in sequential learning
        controlQueue = ControlTarget.allCases
        learnNextControl()
    }
    
    /// Move to next control
    private func learnNextControl() {
        guard currentControlIndex < controlQueue.count else {
            completeLearning()
            return
        }
        
        currentControl = controlQueue[currentControlIndex]
        receivedMIDI = nil
        capturedMIDISource = nil
        confirmationPending = false
        showDuplicateWarning = false
        pendingDuplicateOverwrite = nil
        
        // Set up MIDI listeners
        setupMIDIListeners()
    }
    
    /// Set up MIDI input capture
    private func setupMIDIListeners() {
        midiManager.onCC = { [weak self] channel, cc, value in
            print("🎯 ┌─ MIDI RECEIVED in learning mode")
            print("🎯 ├─ Channel: \(channel), CC: \(cc), Value: \(value)")
            
            DispatchQueue.main.async {
                // Track all CC numbers received
                self?.allReceivedCCs.insert(cc)
                print("🎯 ├─ Tracked CC#\(cc) (total unique: \(self?.allReceivedCCs.count ?? 0))")
                
                // Log to debug output
                let logEntry = "Ch\(channel) CC#\(cc) Val:\(value)"
                self?.debugMIDILog.insert(logEntry, at: 0)
                if self?.debugMIDILog.count ?? 0 > 20 {
                    self?.debugMIDILog.removeLast()  // Keep last 20 entries
                }
            }
            
            self?.capturedMIDISource = .midiCC(channel: channel, cc: cc)
            print("🎯 ├─ Captured source: midiCC(channel: \(channel), cc: \(cc))")
            self?.showReceivedMIDI(sourceType: "CC", details: "Channel \(channel), CC #\(cc), Value: \(value)")
            print("🎯 └─ MIDI RECEIVED: STORED ✓")
        }
        
        midiManager.onNoteOn = { [weak self] channel, note, velocity in
            DispatchQueue.main.async {
                let logEntry = "Ch\(channel) Note#\(note) Vel:\(velocity)"
                self?.debugMIDILog.insert(logEntry, at: 0)
                if self?.debugMIDILog.count ?? 0 > 20 {
                    self?.debugMIDILog.removeLast()
                }
            }
            
            self?.capturedMIDISource = .midiNote(channel: channel, note: note)
            self?.showReceivedMIDI(sourceType: "Note", details: "Channel \(channel), Note #\(note), Velocity: \(velocity)")
        }
    }
    
    /// Called when MIDI input is received
    private func showReceivedMIDI(sourceType: String, details: String) {
        print("📺 ┌─ SHOW RECEIVED MIDI")
        print("📺 ├─ Type: \(sourceType)")
        print("📺 ├─ Details: \(details)")
        
        DispatchQueue.main.async {
            self.receivedMIDI = "\(sourceType): \(details)"
            self.confirmationPending = true
            print("📺 ├─ Set UI receivedMIDI and confirmationPending=true")
            print("📺 └─ Ready for accept/reject button")
        }
    }
    
    /// Accept the received MIDI mapping (check for duplicates first)
    func acceptMapping() {
        print("📚 ┌─ ACCEPT MAPPING: START")
        print("📚 ├─ Index: \(currentControlIndex)/\(controlQueue.count)")
        
        // Guard: ensure we're still in valid learning bounds
        guard currentControlIndex < controlQueue.count else {
            print("📚 ├─ ❌ ERROR: Index out of bounds!")
            print("📚 └─ ACCEPT MAPPING: FAILED")
            return
        }
        guard let source = capturedMIDISource, let target = currentControl else {
            print("📚 ├─ ❌ ERROR: Missing source or target!")
            print("📚 │    source: \(capturedMIDISource != nil ? "✓" : "nil")")
            print("📚 │    target: \(currentControl != nil ? "✓" : "nil")")
            print("📚 └─ ACCEPT MAPPING: FAILED")
            return
        }
        
        print("📚 ├─ Source: \(source)")
        print("📚 ├─ Target: \(target.displayName)")
        
        // Check if this MIDI source is already mapped (unless multi-mappable)
        if !multiMappableControls.contains(target), let existingTarget = mapper.findTargetForSource(source), existingTarget != target {
            print("📚 ├─ ⚠️  DUPLICATE: CC already mapped to \(existingTarget.displayName)")
            // Show warning
            pendingDuplicateOverwrite = source
            showDuplicateWarning = true
            print("📚 └─ Showing duplicate warning")
            return
        }
        
        // Proceed with mapping
        print("📚 ├─ Calling mapper.assign()...")
        mapper.assign(source: source, to: target)
        successCount += 1
        print("📚 ├─ Mapping complete, success count: \(successCount)")
        
        // Clean up and move to next
        cleanupMIDIListeners()
        currentControlIndex += 1
        print("📚 ├─ Moved to index: \(currentControlIndex)")
        
        // Ensure we don't exceed bounds before calling learnNextControl
        if currentControlIndex >= controlQueue.count {
            print("📚 ├─ All controls mapped, completing learning...")
            completeLearning()
            print("📚 └─ ACCEPT MAPPING: COMPLETE ✓ (FINAL)")
        } else {
            print("📚 ├─ Moving to next control...")
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
                self.learnNextControl()
            }
            print("📚 └─ ACCEPT MAPPING: COMPLETE ✓ (NEXT)")
        }
    }
    
    /// Confirm overwriting an existing mapping
    func confirmOverwriteMapping() {
        guard currentControlIndex < controlQueue.count else { return }
        guard let source = pendingDuplicateOverwrite, let currentTarget = currentControl else { return }
        
        showDuplicateWarning = false
        
        // Remove old mapping from source
        mapper.removeMapping(source: source)
        
        // Assign new mapping (don't re-queue the old target - user can remap manually if needed)
        mapper.assign(source: source, to: currentTarget)
        successCount += 1
        
        cleanupMIDIListeners()
        currentControlIndex += 1
        
        // Ensure we don't exceed bounds before calling learnNextControl
        if currentControlIndex >= controlQueue.count {
            completeLearning()
        } else {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
                self.learnNextControl()
            }
        }
    }
    
    /// Cancel overwrite and go back to receiving MIDI
    func cancelOverwrite() {
        showDuplicateWarning = false
        pendingDuplicateOverwrite = nil
        rejectMapping()
    }
    
    /// Reject the received MIDI and wait for new input
    func rejectMapping() {
        capturedMIDISource = nil
        receivedMIDI = nil
        confirmationPending = false
        setupMIDIListeners()
    }
    
    /// Skip this control
    func skipControl() {
        guard currentControlIndex < controlQueue.count else { return }
        
        skipCount += 1
        cleanupMIDIListeners()
        currentControlIndex += 1
        
        // Ensure we don't exceed bounds before calling learnNextControl
        if currentControlIndex >= controlQueue.count {
            completeLearning()
        } else {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
                self.learnNextControl()
            }
        }
    }
    
    /// Clean up MIDI listeners
    private func cleanupMIDIListeners() {
        midiManager.onCC = nil
        midiManager.onNoteOn = nil
    }
    
    /// Complete learning mode
    private func completeLearning() {
        cleanupMIDIListeners()
        isLearning = false
    }
}
