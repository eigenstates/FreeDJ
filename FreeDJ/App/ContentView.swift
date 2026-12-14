import SwiftUI

// MARK: - File Browser MIDI State Manager (used by both macOS and iOS)
class FileBrowserMIDIState: ObservableObject {
    var scrollCallback: ((Int) -> Void)?  // direction: -1 (up) or +1 (down)
    var selectCallback: (() -> Void)?
    var backCallback: (() -> Void)?
    
    func scroll(direction: Int) { scrollCallback?(direction) }
    func select() { selectCallback?() }
    func back() { backCallback?() }
}

#if os(macOS)
struct ContentView: View {
    let audioEngine: AudioEngine
    @ObservedObject var libraryIndex: AudioLibraryIndex
    let midiManager: MIDIInputManager

    @StateObject private var waveformA: WaveformData
    @StateObject private var waveformB: WaveformData
    @StateObject private var controlMapper = ControlMapper()
    @StateObject private var autoplay: PlaylistAutoplayController
    @StateObject private var playlistManager: PlaylistManager

    private enum ActiveSheet: Identifiable {
        case browserA, browserB, playlists, settings
        var id: Int { hashValue }
    }
    @State private var activeSheet: ActiveSheet? = nil
    @State private var pendingAutoplayPlaylist: Playlist? = nil
    @StateObject private var fileBrowserState = FileBrowserMIDIState()

    private let colorA = Color(red: 0.17, green: 0.5, blue: 1.0)
    private let colorB = Color(red: 1.0, green: 0.5, blue: 0.0)

    init(audioEngine: AudioEngine, libraryIndex: AudioLibraryIndex, midiManager: MIDIInputManager) {
        print("📺 ContentView initializing...")
        self.audioEngine = audioEngine
        self.libraryIndex = libraryIndex
        self.midiManager = midiManager
        _waveformA      = StateObject(wrappedValue: WaveformData(deck: audioEngine.deckA))
        _waveformB      = StateObject(wrappedValue: WaveformData(deck: audioEngine.deckB))
        _autoplay       = StateObject(wrappedValue: PlaylistAutoplayController(audioEngine: audioEngine))
        _playlistManager = StateObject(wrappedValue: PlaylistManager.shared)
        print("✓ ContentView initialized, about to create ControlMapper...")
    }

    var body: some View {
        VStack(spacing: 0) {

            // ── Top toolbar ──────────────────────────────────────────────────
            HStack {
                Text("FreeDJ")
                    .font(.system(size: 16, weight: .bold, design: .rounded))
                    .foregroundStyle(.white)
                Spacer()
                Button("Settings") { activeSheet = .settings }
                    .buttonStyle(ToolbarButtonStyle())
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
            .background(Color(white: 0.08))

            // ── Waveform stack (full width) ──────────────────────────────────
            VStack(spacing: 2) {
                waveformPanel(deck: audioEngine.deckA, data: waveformA, color: colorA,
                              iconSide: true,
                              showBrowser: Binding(get: { activeSheet == .browserA },
                                                   set: { activeSheet = $0 ? .browserA : nil }))
                waveformPanel(deck: audioEngine.deckB, data: waveformB, color: colorB,
                              iconSide: false,
                              showBrowser: Binding(get: { activeSheet == .browserB },
                                                   set: { activeSheet = $0 ? .browserB : nil }))
            }
            .frame(height: 180)

            // ── Channel strips + VU meters ────────────────────────────────────
            HStack(alignment: .top, spacing: 0) {
                ChannelStripView(deck: audioEngine.deckA, accentColor: colorA, mirrored: false)
                    .frame(maxWidth: .infinity)

                VStack(spacing: 0) {
                    MasterSectionView(
                        audioEngine: audioEngine,
                        autoplay: autoplay,
                        onAutoplayTap: { activeSheet = .playlists }
                    )
                }
                .frame(width: 100)

                ChannelStripView(deck: audioEngine.deckB, accentColor: colorB, mirrored: true)
                    .frame(maxWidth: .infinity)
            }
            .padding(.horizontal, 8)
            .padding(.top, 8)

            // ── Crossfader ────────────────────────────────────────────────────
            HStack {
                Spacer()
                CrossfaderView(value: Binding(get: { audioEngine.crossfader }, set: { audioEngine.crossfader = $0 }))
                    .frame(maxWidth: 400)
                Spacer()
            }
            .padding(.vertical, 12)
            .background(Color(white: 0.08))
        }
        .background(Color(white: 0.12))
        .preferredColorScheme(.dark)
        .sheet(item: $activeSheet) { sheet in
            switch sheet {
            case .browserA:
                FileBrowserView(deck: audioEngine.deckA, libraryIndex: libraryIndex,
                                playlistManager: playlistManager, midiState: fileBrowserState,
                                onPlaylistSelect: { pl in autoplay.activate(playlist: pl) },
                                onTrackSelect: { url, bpm in autoplay.enqueueManualTrack(url, knownBPM: bpm, onDeckA: true) })
            case .browserB:
                FileBrowserView(deck: audioEngine.deckB, libraryIndex: libraryIndex,
                                playlistManager: playlistManager, midiState: fileBrowserState,
                                onPlaylistSelect: { pl in autoplay.activate(playlist: pl) },
                                onTrackSelect: { url, bpm in autoplay.enqueueManualTrack(url, knownBPM: bpm, onDeckA: false) })
            case .playlists:
                PlaylistManagerView(
                    manager: playlistManager,
                    libraryIndex: libraryIndex,
                    autoplay: autoplay,
                    onSelect: { pl, index in
                        activeSheet = nil
                        autoplay.activate(playlist: pl, startIndex: index)
                    }
                )
                .frame(minWidth: 400, minHeight: 500)
            case .settings:
                SettingsView(controlMapper: controlMapper, midiManager: midiManager,
                             audioEngine: audioEngine, libraryIndex: libraryIndex)
            }
        }
        // Wire up cue routing callbacks and MIDI control dispatch
        .onAppear {
            audioEngine.deckA.onCueChanged = { [weak audioEngine] deck in audioEngine?.updateCueRouting(for: deck) }
            audioEngine.deckB.onCueChanged = { [weak audioEngine] deck in audioEngine?.updateCueRouting(for: deck) }
            
            // Wire MIDI input to control mapper
            midiManager.onCC = { [weak controlMapper, weak audioEngine] channel, cc, value in
                guard let mapper = controlMapper, let engine = audioEngine else { return }
                var crossfader = engine.crossfader
                mapper.handleCC(cc: cc, midiChannel: channel, value: value,
                               deckA: engine.deckA, deckB: engine.deckB,
                               crossfader: &crossfader,
                               onFileBrowserBack: { self.fileBrowserState.back() },
                               openBrowserA: { self.activeSheet = .browserA },
                               openBrowserB: { self.activeSheet = .browserB },
                               fileBrowserScroll: { direction in self.fileBrowserState.scroll(direction: direction) },
                               fileBrowserSelect: { self.fileBrowserState.select() })
                engine.crossfader = crossfader
            }
        }
        // macOS menu bar shortcuts
        .onReceive(NotificationCenter.default.publisher(for: .openFileDeckA)) { _ in activeSheet = .browserA }
        .onReceive(NotificationCenter.default.publisher(for: .openFileDeckB)) { _ in activeSheet = .browserB }
        // Keyboard input via global event monitor
        .keyboardHandler(mapper: controlMapper, deckA: audioEngine.deckA, deckB: audioEngine.deckB,
                        crossfader: Binding(get: { audioEngine.crossfader },
                                           set: { audioEngine.crossfader = $0 }),
                        onFileBrowserBack: { 
                            // TODO: Navigate up directory in file browser
                        },
                        openBrowserA: { activeSheet = .browserA },
                        openBrowserB: { activeSheet = .browserB },
                        sheetIsOpen: activeSheet != nil)
    }

    // MARK: - Waveform panel with overlay browser icon + filename
    @ViewBuilder
    private func waveformPanel(deck: DeckController, data: WaveformData, color: Color,
                                iconSide: Bool, showBrowser: Binding<Bool>) -> some View {
        WaveformView(data: data, deck: deck, accentColor: color)
            .overlay(alignment: iconSide ? .topLeading : .topTrailing) {
                HStack(spacing: 6) {
                    if !iconSide {
                        Text(deck.fileName)
                            .lineLimit(1)
                            .font(.system(size: 11))
                            .foregroundStyle(.white.opacity(0.85))
                    }
                    Button {
                        showBrowser.wrappedValue = true
                    } label: {
                        Image(systemName: "folder.fill")
                            .font(.system(size: 16))
                            .foregroundStyle(color)
                            .padding(6)
                            .background(Color.black.opacity(0.5))
                            .clipShape(RoundedRectangle(cornerRadius: 6))
                    }
                    .buttonStyle(.plain)
                    if iconSide {
                        Text(deck.fileName)
                            .lineLimit(1)
                            .font(.system(size: 11))
                            .foregroundStyle(.white.opacity(0.85))
                    }
                }
                .padding(6)
            }
            // Heart / Favorites button on the opposite corner from the folder icon
            .overlay(alignment: iconSide ? .topTrailing : .topLeading) {
                if let url = deck.loadedFileURL {
                    let isFav = playlistManager.isFavorite(url)
                    Button {
                        playlistManager.toggleFavorite(url)
                    } label: {
                        Image(systemName: isFav ? "heart.fill" : "heart")
                            .font(.system(size: 14))
                            .foregroundStyle(isFav ? .red : .white.opacity(0.6))
                            .padding(6)
                            .background(Color.black.opacity(0.5))
                            .clipShape(RoundedRectangle(cornerRadius: 6))
                    }
                    .buttonStyle(.plain)
                    .padding(6)
                }
            }
    }
}

struct ToolbarButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 12, weight: .medium))
            .foregroundStyle(.white)
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(Color.white.opacity(configuration.isPressed ? 0.2 : 0.08))
            .clipShape(RoundedRectangle(cornerRadius: 6))
    }
}
#endif // os(macOS)

