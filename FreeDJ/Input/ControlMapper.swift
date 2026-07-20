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

enum ControlTarget: String, Codable, CaseIterable {
    case deckAVolUp, deckAVolDown
    case deckAPanLeft, deckAPanRight
    case deckAPlayPause, deckACue
    case deckBVolUp, deckBVolDown
    case deckBPanLeft, deckBPanRight
    case deckBPlayPause, deckBCue
    case crossfadeLeft, crossfadeRight
    case allPlay, allStop

    var displayName: String {
        switch self {
        case .deckAVolUp:       return "Deck A — Volume Up"
        case .deckAVolDown:     return "Deck A — Volume Down"
        case .deckAPanLeft:     return "Deck A — Pan Left"
        case .deckAPanRight:    return "Deck A — Pan Right"
        case .deckAPlayPause:   return "Deck A — Play/Pause"
        case .deckACue:         return "Deck A — Cue Toggle"
        case .deckBVolUp:       return "Deck B — Volume Up"
        case .deckBVolDown:     return "Deck B — Volume Down"
        case .deckBPanLeft:     return "Deck B — Pan Left"
        case .deckBPanRight:    return "Deck B — Pan Right"
        case .deckBPlayPause:   return "Deck B — Play/Pause"
        case .deckBCue:         return "Deck B — Cue Toggle"
        case .crossfadeLeft:    return "Crossfader — Left"
        case .crossfadeRight:   return "Crossfader — Right"
        case .allPlay:          return "Global — Play All"
        case .allStop:          return "Global — Stop All"
        }
    }
}

// MARK: - ControlMapper

final class ControlMapper: ObservableObject {

    private var map: [MappingSource: ControlTarget] = [:]
    private let persistURL: URL = {
        let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        let dir = support.appendingPathComponent("FreeDJ", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("mappings.json")
    }()

    init() {
        if load() == nil {
            applyDefaults()
        }
    }

    // MARK: - Default mappings
    private func applyDefaults() {
        map = [
            .key("w"): .deckAVolUp,
            .key("s"): .deckAVolDown,
            .key("a"): .deckAPanLeft,
            .key("d"): .deckAPanRight,
            .key("i"): .deckBVolUp,
            .key("k"): .deckBVolDown,
            .key("j"): .deckBPanLeft,
            .key("l"): .deckBPanRight,
            .key("ArrowLeft"):  .crossfadeLeft,
            .key("ArrowRight"): .crossfadeRight,
        ]
        save()
    }

    // MARK: - Dispatch
    func handle(source: MappingSource, deckA: DeckController, deckB: DeckController,
                crossfader: inout Float, step: Float = 0.05) {
        guard let target = map[source] else { return }
        let cf = 0.02 as Float
        switch target {
        case .deckAVolUp:     deckA.volume   = min(1, deckA.volume + step)
        case .deckAVolDown:   deckA.volume   = max(0, deckA.volume - step)
        case .deckAPanLeft:   deckA.pan      = max(-1, deckA.pan - step)
        case .deckAPanRight:  deckA.pan      = min(1,  deckA.pan + step)
        case .deckAPlayPause: deckA.togglePlayPause()
        case .deckACue:       deckA.isCueActive.toggle()
        case .deckBVolUp:     deckB.volume   = min(1, deckB.volume + step)
        case .deckBVolDown:   deckB.volume   = max(0, deckB.volume - step)
        case .deckBPanLeft:   deckB.pan      = max(-1, deckB.pan - step)
        case .deckBPanRight:  deckB.pan      = min(1,  deckB.pan + step)
        case .deckBPlayPause: deckB.togglePlayPause()
        case .deckBCue:       deckB.isCueActive.toggle()
        case .crossfadeLeft:  crossfader     = max(-1, crossfader - cf)
        case .crossfadeRight: crossfader     = min(1,  crossfader + cf)
        case .allPlay:        deckA.play();  deckB.play()
        case .allStop:        deckA.pause(); deckB.pause()
        }
    }

    /// For MIDI CC (0‑127) mapped to a continuous control
    func handleCC(cc: Int, midiChannel: Int, value: Int, deckA: DeckController, deckB: DeckController,
                  crossfader: inout Float) {
        let source = MappingSource.midiCC(channel: midiChannel, cc: cc)
        guard let target = map[source] else { return }
        let normalised = Float(value) / 127.0
        switch target {
        case .deckAVolUp, .deckAVolDown:   deckA.volume   = normalised
        case .deckAPanLeft, .deckAPanRight: deckA.pan     = normalised * 2 - 1
        case .deckBVolUp, .deckBVolDown:   deckB.volume   = normalised
        case .deckBPanLeft, .deckBPanRight: deckB.pan     = normalised * 2 - 1
        case .crossfadeLeft, .crossfadeRight: crossfader  = normalised * 2 - 1
        default: break
        }
    }

    // MARK: - Learn mode
    func assign(source: MappingSource, to target: ControlTarget) {
        // Remove any existing binding for this target to avoid duplicates
        map = map.filter { $0.value != target }
        map[source] = target
        save()
    }

    func clearMapping(for target: ControlTarget) {
        map = map.filter { $0.value != target }
        save()
    }

    func currentSource(for target: ControlTarget) -> MappingSource? {
        map.first(where: { $0.value == target })?.key
    }

    func resetToDefaults() {
        map.removeAll()
        applyDefaults()
    }

    // MARK: - Persistence
    private func save() {
        struct Entry: Codable { var source: MappingSource; var target: ControlTarget }
        let entries = map.map { Entry(source: $0.key, target: $0.value) }
        if let data = try? JSONEncoder().encode(entries) {
            try? data.write(to: persistURL)
        }
    }

    @discardableResult
    private func load() -> Bool? {
        guard let data = try? Data(contentsOf: persistURL) else { return nil }
        struct Entry: Codable { var source: MappingSource; var target: ControlTarget }
        guard let entries = try? JSONDecoder().decode([Entry].self, from: data) else { return nil }
        map = Dictionary(uniqueKeysWithValues: entries.map { ($0.source, $0.target) })
        return true
    }
}
