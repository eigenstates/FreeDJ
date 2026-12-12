import SwiftUI
import Combine

#if os(iOS)
import UIKit

class AppDelegate: UIResponder, UIApplicationDelegate {
    static var orientationLock = UIInterfaceOrientationMask.landscape
    
    func application(_ application: UIApplication, supportedInterfaceOrientationsFor window: UIWindow?) -> UIInterfaceOrientationMask {
        return AppDelegate.orientationLock
    }
}
#endif

@main
struct FreeDJApp: App {
#if os(iOS)
    @UIApplicationDelegateAdaptor(AppDelegate.self) var appDelegate
#endif
    
    @StateObject private var audioEngine = AudioEngine()
    @StateObject private var libraryIndex = AudioLibraryIndex()
    #if os(iOS)
    @StateObject private var indexer = AudioLibraryIndexer.shared
    #else
    @StateObject private var indexer = AudioLibraryIndexer()
    #endif
    @StateObject private var midiManager = MIDIInputManager()
    
    @State private var showLibraryScanFlow = false
    @State private var autoIndexRoot: URL?
    
    init() {
        print("🚀 FreeDJApp.init() called...")
        let logFile = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
            .appendingPathComponent("FreeDJ", isDirectory: true)
            .appendingPathComponent("debug.log")
        do {
            let content = try String(contentsOf: logFile, encoding: .utf8)
            let updated = content + "\n🚀 FreeDJApp.init() called"
            try updated.write(to: logFile, atomically: true, encoding: .utf8)
        } catch {
            try? "🚀 FreeDJApp.init() called (new file)".write(to: logFile, atomically: true, encoding: .utf8)
        }
    }

    var body: some Scene {
        WindowGroup {
            mainContentView
                .environmentObject(audioEngine)
                .environmentObject(libraryIndex)
                .environmentObject(midiManager)
                .sheet(isPresented: $showLibraryScanFlow) {
                    LibraryScanFlowView(
                        indexer: indexer,
                        autoStartRoot: autoIndexRoot,
                        onDiscovered: { libraryIndex.update(with: $0) },
                        onComplete: { indexedFiles in
                            if let files = indexedFiles {
                                libraryIndex.update(with: files)
                                UserDefaults.standard.set(true, forKey: "FreeDJ.libraryIndexed")
                            }
                            showLibraryScanFlow = false
                        }
                    )
                }
                .onAppear { checkFirstLaunch() }
#if os(macOS)
                .frame(minWidth: 1100, minHeight: 700)
#endif
        }
#if os(macOS)
        .windowStyle(.hiddenTitleBar)
        .commands {
            CommandGroup(replacing: .newItem) {}
            CommandGroup(after: .newItem) {
                Button("Open File for Deck A…") {
                    NotificationCenter.default.post(name: .openFileDeckA, object: nil)
                }
                .keyboardShortcut("o", modifiers: .command)
                Button("Open File for Deck B…") {
                    NotificationCenter.default.post(name: .openFileDeckB, object: nil)
                }
                .keyboardShortcut("o", modifiers: [.command, .shift])
            }
        }
#endif
    }
    
    @ViewBuilder
    var mainContentView: some View {
#if os(iOS)
        IOSMainView(audioEngine: audioEngine, libraryIndex: libraryIndex, midiManager: midiManager)
#else
        // macOS: full DJ interface
        ContentView(audioEngine: audioEngine, libraryIndex: libraryIndex, midiManager: midiManager)
            .frame(minWidth: 1100, minHeight: 700)
            .sheet(isPresented: $showLibraryScanFlow) {
                LibraryScanFlowView(indexer: indexer, onComplete: { indexedFiles in
                    if let files = indexedFiles {
                        libraryIndex.update(with: files)
                    }
                    showLibraryScanFlow = false
                })
            }
#endif
    }
    
    private func checkFirstLaunch() {
        let suppressed = UserDefaults.standard.bool(forKey: "FreeDJ.suppressIndexPrompt")
        #if os(iOS)
        // Saved playlists need folder access even when the cached index skips discovery.
        let musicRootManager = IOSMusicRootManager.shared
        if UserDefaults.standard.bool(forKey: "FreeDJ.discoveryPending") {
            let root = musicRootManager.musicRootURL
            indexer.startIndexing(from: root, existing: libraryIndex.files,
                                 onBatch: { libraryIndex.update(with: $0) }) {
                libraryIndex.update(with: $0)
            }
            return
        }
        #endif
        
        // If index already exists, don't show prompt
        let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("FreeDJ")
        let indexURL = appSupport.appendingPathComponent("AudioIndex.json")
        guard !FileManager.default.fileExists(atPath: indexURL.path) else {
            UserDefaults.standard.set(true, forKey: "FreeDJ.libraryIndexed")
            return
        }

#if os(iOS)
        if let savedRoot = musicRootManager.activeURL {
            autoIndexRoot = savedRoot
            showLibraryScanFlow = true
            return
        }
#endif

        guard !suppressed else { return }
        
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) {
            showLibraryScanFlow = true
        }
    }
}

#if os(iOS)
private struct IOSMainView: View {
    let audioEngine: AudioEngine
    @ObservedObject var libraryIndex: AudioLibraryIndex
    let midiManager: MIDIInputManager

    @StateObject private var waveformA: WaveformData
    @StateObject private var waveformB: WaveformData
    @StateObject private var controlMapper = ControlMapper()
    @StateObject private var fileBrowserState = FileBrowserMIDIState()
    @StateObject private var autoplay: PlaylistAutoplayController
    @StateObject private var playlistManager: PlaylistManager

    @State private var showBrowserA = false
    @State private var showBrowserB = false
    @State private var showSettings = false
    @State private var showPlaylistManager = false

    private let colorA = Color(red: 0.17, green: 0.5, blue: 1.0)
    private let colorB = Color(red: 1.0, green: 0.5, blue: 0.0)
    private var isPad: Bool { UIDevice.current.userInterfaceIdiom == .pad }

    init(audioEngine: AudioEngine, libraryIndex: AudioLibraryIndex, midiManager: MIDIInputManager) {
        self.audioEngine = audioEngine
        self.libraryIndex = libraryIndex
        self.midiManager = midiManager
        _waveformA       = StateObject(wrappedValue: WaveformData(deck: audioEngine.deckA))
        _waveformB       = StateObject(wrappedValue: WaveformData(deck: audioEngine.deckB))
        _autoplay        = StateObject(wrappedValue: PlaylistAutoplayController(audioEngine: audioEngine))
        _playlistManager = StateObject(wrappedValue: PlaylistManager.shared)
    }

    var body: some View {
        GeometryReader { geo in
            ZStack {
                Color(white: 0.12).ignoresSafeArea()

                VStack(spacing: 0) {
                    toolbar

                    if isPad {
                        ipadLayout(in: geo.size)
                    } else {
                        iphoneLayout(in: geo.size)
                    }
                }
            }
        }
        .safeAreaInset(edge: .bottom) {
            if !isPad {
                CrossfaderView(value: Binding(get: { audioEngine.crossfader }, set: { audioEngine.crossfader = $0 }))
                    .frame(height: 44)
                    .padding(.horizontal, 10)
                    .padding(.top, 4)
                    .padding(.bottom, 2)
                    .background(Color(white: 0.08).opacity(0.96))
            }
        }
        .preferredColorScheme(.dark)
        .sheet(isPresented: $showBrowserA) {
            FileBrowserView(deck: audioEngine.deckA, libraryIndex: libraryIndex,
                            playlistManager: playlistManager, midiState: fileBrowserState,
                            onPlaylistSelect: { pl in autoplay.activate(playlist: pl) })
        }
        .sheet(isPresented: $showBrowserB) {
            FileBrowserView(deck: audioEngine.deckB, libraryIndex: libraryIndex,
                            playlistManager: playlistManager, midiState: fileBrowserState,
                            onPlaylistSelect: { pl in autoplay.activate(playlist: pl) })
        }
        .sheet(isPresented: $showSettings) {
            SettingsView(controlMapper: controlMapper, midiManager: midiManager, audioEngine: audioEngine, libraryIndex: libraryIndex)
        }
        .sheet(isPresented: $showPlaylistManager) {
            PlaylistManagerView(
                manager: playlistManager,
                libraryIndex: libraryIndex,
                onSelect: { pl in
                    showPlaylistManager = false
                    autoplay.activate(playlist: pl)
                }
            )
        }
        .onAppear {
            audioEngine.deckA.cachedBPM = { [weak libraryIndex] url in
                libraryIndex?.files.first(where: { $0.url.standardizedFileURL == url.standardizedFileURL })?.bpm
            }
            audioEngine.deckB.cachedBPM = audioEngine.deckA.cachedBPM
            audioEngine.deckA.onMetadataLoaded = { [weak libraryIndex] url, duration, bpm in
                libraryIndex?.updateMetadata(for: url, duration: duration, bpm: bpm)
            }
            audioEngine.deckB.onMetadataLoaded = { [weak libraryIndex] url, duration, bpm in
                libraryIndex?.updateMetadata(for: url, duration: duration, bpm: bpm)
            }
            midiManager.onCC = { [weak controlMapper, weak audioEngine] channel, cc, value in
                guard let mapper = controlMapper, let engine = audioEngine else { return }
                var crossfader = engine.crossfader
                mapper.handleCC(cc: cc, midiChannel: channel, value: value,
                                deckA: engine.deckA, deckB: engine.deckB,
                                crossfader: &crossfader,
                                onFileBrowserBack: { },
                                openBrowserA: { self.showBrowserA = true },
                                openBrowserB: { self.showBrowserB = true },
                                fileBrowserScroll: { direction in self.fileBrowserState.scroll(direction: direction) },
                                fileBrowserSelect: { self.fileBrowserState.select() })
                engine.crossfader = crossfader
            }
        }
    }

    private var toolbar: some View {
        HStack(spacing: 8) {
            Text("FreeDJ")
                .font(.system(size: isPad ? 16 : 14, weight: .bold, design: .rounded))
                .foregroundStyle(.white)

            Spacer()

            Button("Settings") { showSettings = true }
                .font(.system(size: isPad ? 12 : 11, weight: .medium))
                .foregroundStyle(.white)
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(Color.white.opacity(0.12))
                .clipShape(RoundedRectangle(cornerRadius: 5))
        }
        .padding(.horizontal, isPad ? 12 : 8)
        .padding(.vertical, 6)
        .background(Color(white: 0.08))
    }

    @ViewBuilder
    private func iphoneLayout(in size: CGSize) -> some View {
        VStack(spacing: 4) {
            HStack(spacing: 4) {
                waveformLane(deck: audioEngine.deckA, data: waveformA, color: colorA, showBrowser: $showBrowserA)
                    .frame(maxWidth: .infinity)
                    .frame(height: 74)

                waveformLane(deck: audioEngine.deckB, data: waveformB, color: colorB, showBrowser: $showBrowserB)
                    .frame(maxWidth: .infinity)
                    .frame(height: 74)
            }

            HStack(alignment: .top, spacing: 4) {
                ChannelStripView(deck: audioEngine.deckA, accentColor: colorA, mirrored: false, compact: true)
                    .frame(maxWidth: .infinity)

                VStack(spacing: 4) {
                MasterSectionView(audioEngine: audioEngine, autoplay: autoplay,
                                  compact: true, onAutoplayTap: { showPlaylistManager = true })
                    .frame(width: 54)
                }

                ChannelStripView(deck: audioEngine.deckB, accentColor: colorB, mirrored: true, compact: true)
                    .frame(maxWidth: .infinity)
            }
        }
        .padding(.top, 4)
        .padding(.horizontal, 4)
        .padding(.bottom, 8)
    }

    @ViewBuilder
    private func ipadLayout(in size: CGSize) -> some View {
        HStack(alignment: .top, spacing: 10) {
            VStack(spacing: 6) {
                waveformLane(deck: audioEngine.deckA, data: waveformA, color: colorA, showBrowser: $showBrowserA)
                    .frame(height: 124)

                ChannelStripView(deck: audioEngine.deckA, accentColor: colorA, mirrored: false)
                    .frame(maxWidth: .infinity)
            }

            VStack(spacing: 10) {
                MasterSectionView(audioEngine: audioEngine, autoplay: autoplay,
                                  onAutoplayTap: { showPlaylistManager = true })
                    .frame(width: 96)

                CrossfaderView(value: Binding(get: { audioEngine.crossfader }, set: { audioEngine.crossfader = $0 }))
                    .frame(height: 64)
            }

            VStack(spacing: 6) {
                waveformLane(deck: audioEngine.deckB, data: waveformB, color: colorB, showBrowser: $showBrowserB)
                    .frame(height: 124)

                ChannelStripView(deck: audioEngine.deckB, accentColor: colorB, mirrored: true)
                    .frame(maxWidth: .infinity)
            }
        }
        .padding(10)
    }

    @ViewBuilder
    private func waveformLane(deck: DeckController, data: WaveformData, color: Color,
                              showBrowser: Binding<Bool>) -> some View {
        VStack(spacing: 4) {
            WaveformView(data: data, deck: deck, accentColor: color)
                .overlay(alignment: .topTrailing) {
                    Button(action: { showBrowser.wrappedValue = true }) {
                        Image(systemName: "folder.fill")
                            .font(.system(size: 13))
                            .foregroundStyle(color)
                            .padding(5)
                            .background(Color.black.opacity(0.45))
                            .clipShape(RoundedRectangle(cornerRadius: 5))
                    }
                    .padding(5)
                }
                .overlay(alignment: .topLeading) {
                    if let url = deck.loadedFileURL {
                        let isFav = playlistManager.isFavorite(url)
                        Button { playlistManager.toggleFavorite(url) } label: {
                            Image(systemName: isFav ? "heart.fill" : "heart")
                                .font(.system(size: 13))
                                .foregroundStyle(isFav ? .red : .white.opacity(0.6))
                                .padding(5)
                                .background(Color.black.opacity(0.45))
                                .clipShape(RoundedRectangle(cornerRadius: 5))
                        }
                        .padding(5)
                    }
                }

            HStack(spacing: 6) {
                Button(action: { deck.togglePlayPause() }) {
                    Image(systemName: deck.isPlaying ? "pause.fill" : "play.fill")
                        .font(.system(size: 11, weight: .bold))
                        .frame(width: 28, height: 24)
                        .background(deck.isPlaying ? color : Color(white: 0.16))
                        .foregroundStyle(.white)
                        .clipShape(RoundedRectangle(cornerRadius: 4))
                }

                Button(action: { deck.isCueActive.toggle() }) {
                    Image(systemName: "headphones")
                        .font(.system(size: 11, weight: .medium))
                        .frame(width: 28, height: 24)
                        .background(deck.isCueActive ? color : Color(white: 0.16))
                        .foregroundStyle(.white)
                        .clipShape(RoundedRectangle(cornerRadius: 4))
                }

                Button(action: { deck.rewindToBeginning() }) {
                    Image(systemName: "backward.end.fill")
                        .font(.system(size: 11, weight: .medium))
                        .frame(width: 28, height: 24)
                        .background(Color(white: 0.16))
                        .foregroundStyle(.white)
                        .clipShape(RoundedRectangle(cornerRadius: 4))
                }

                Spacer()

                Text(deck.fileName)
                    .lineLimit(1)
                    .font(.system(size: 10))
                    .foregroundStyle(.white.opacity(0.8))
            }
        }
    }
}
#endif

// Single sheet that manages prompt → indexing state internally, no dismiss/re-present needed
struct LibraryScanFlowView: View {
    @ObservedObject var indexer: AudioLibraryIndexer
    var autoStartRoot: URL? = nil
    var onDiscovered: (([IndexedAudioFile]) -> Void)? = nil
    var onComplete: ([IndexedAudioFile]?) -> Void
    
    @State private var phase: Phase = .prompt
    @State private var dontShowAgain = false
    @State private var didAutoStart = false
    
    enum Phase { case prompt, indexing }
    
    var body: some View {
        Group {
            if phase == .prompt {
                promptContent
            } else {
                indexingContent
            }
        }
        .frame(width: 480)
        .background(Color(white: 0.1))
        .preferredColorScheme(.dark)
        #if os(macOS)
        .interactiveDismissDisabled(phase == .indexing && indexer.isIndexing)
        #endif
        .onAppear {
            guard let autoStartRoot, !didAutoStart else { return }
            didAutoStart = true
            phase = .indexing
            #if os(iOS)
            indexer.startIndexing(from: autoStartRoot, onBatch: onDiscovered) { indexedFiles in
                onComplete(indexedFiles)
            }
            #else
            indexer.startIndexing(from: autoStartRoot) { indexedFiles in
                onComplete(indexedFiles)
            }
            #endif
        }
    }
    
    private var promptContent: some View {
        VStack(spacing: 0) {
            VStack(spacing: 12) {
                Image(systemName: "music.note.list")
                    .font(.system(size: 40))
                    .foregroundStyle(.cyan)
                Text("Index Your Music Library")
                    .font(.title2)
                    .fontWeight(.semibold)
                #if os(iOS)
                Text("Find songs in your music folder so you can search, create playlists, and start playing without waiting for audio analysis.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 380)
                #else
                Text("FreeDJ can scan your Music folder to build a searchable library with BPM and duration metadata.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 380)
                #endif
            }
            .padding(.top, 32)
            .padding(.horizontal, 32)
            .padding(.bottom, 24)
            
            Divider().opacity(0.2)
            
            VStack(alignment: .leading, spacing: 10) {
                Label("Recursively scans your Music folder", systemImage: "folder.fill")
                #if os(iOS)
                Label("Songs become available as they are found", systemImage: "music.note.list")
                Label("Duration and BPM are read when you load a song", systemImage: "clock")
                #else
                Label("Detects BPM from a short audio sample", systemImage: "waveform")
                Label("Stores duration and file metadata", systemImage: "clock")
                #endif
                Label("You can rescan anytime from Settings", systemImage: "arrow.clockwise")
            }
            .font(.callout)
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 32)
            .padding(.vertical, 20)
            
            Divider().opacity(0.2)
            
            HStack(alignment: .center) {
                Toggle(isOn: $dontShowAgain) {
                    Text("Don't show this again")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
#if os(macOS)
                .toggleStyle(.checkbox)
#endif
                .onReceive(Just(dontShowAgain)) { value in
                    UserDefaults.standard.set(value, forKey: "FreeDJ.suppressIndexPrompt")
                }
                Spacer()
                Button("Not Now") { onComplete(nil) }
#if os(macOS)
                    .keyboardShortcut(.escape)
#endif
                Button("Index Library") { startIndexing() }
                    .buttonStyle(.borderedProminent)
#if os(macOS)
                    .keyboardShortcut(.return)
#endif
            }
            .padding(.horizontal, 32)
            .padding(.vertical, 20)
        }
    }
    
    private var indexingContent: some View {
        VStack(spacing: 20) {
            #if os(iOS)
            Text("Discovering Songs").font(.headline)
            Text("\(indexer.indexedFiles) songs available")
                .foregroundStyle(.secondary)
            Text("Songs become searchable as they are discovered. Audio is analyzed when you load a song.")
                .font(.caption)
            Button("Continue Using FreeDJ") { onComplete(nil) }
                .buttonStyle(.borderedProminent)
            #else
            Text("Indexing Music Library")
                .font(.headline)
            
            VStack(spacing: 12) {
                ProgressView(value: indexer.progress)
                    .tint(.cyan)
                HStack {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Current File").font(.caption).foregroundStyle(.gray)
                        Text(indexer.currentFile.isEmpty ? "Starting..." : indexer.currentFile)
                            .font(.caption2).lineLimit(2).truncationMode(.middle)
                    }
                    Spacer()
                    VStack(alignment: .trailing, spacing: 4) {
                        Text("Progress").font(.caption).foregroundStyle(.gray)
                        Text("\(indexer.indexedFiles)/\(indexer.totalFiles)").font(.caption2)
                    }
                }
                .padding(12)
                .background(Color(white: 0.08))
                .cornerRadius(6)
            }
            
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass.circle").foregroundStyle(.cyan)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Building Index").font(.caption).fontWeight(.medium)
                    Text("BPM and duration analyzed from short audio samples")
                        .font(.caption2).foregroundStyle(.gray)
                }
                Spacer()
            }
            .padding(12)
            .background(Color(white: 0.05))
            .cornerRadius(6)
            
            Spacer()
            #endif
        }
        .padding(24)
        .frame(minHeight: 280)
    }
    
    private func startIndexing() {
        phase = .indexing
        let musicURL: URL
        #if os(macOS)
        musicURL = UserDefaults.standard.url(forKey: "FreeDJ.musicRoot")
            ?? FileManager.default.urls(for: .musicDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Music")
        #else
        musicURL = IOSMusicRootManager.shared.musicRootURL
        #endif
        #if os(iOS)
        indexer.startIndexing(from: musicURL, onBatch: onDiscovered) { indexedFiles in
            onComplete(indexedFiles)
        }
        #else
        indexer.startIndexing(from: musicURL) { indexedFiles in
            onComplete(indexedFiles)
        }
        #endif
    }
}

struct FirstLaunchPromptView: View {
    var onIndex: () -> Void
    var onSkip: () -> Void
    
    @State private var dontShowAgain = false
    
    var body: some View {
        VStack(spacing: 0) {
            // Header
            VStack(spacing: 12) {
                Image(systemName: "music.note.list")
                    .font(.system(size: 40))
                    .foregroundStyle(.cyan)
                Text("Index Your Music Library")
                    .font(.title2)
                    .fontWeight(.semibold)
                Text("FreeDJ can scan your Music folder to build a searchable library with BPM and duration metadata. This makes finding tracks quick and easy.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 380)
            }
            .padding(.top, 32)
            .padding(.horizontal, 32)
            .padding(.bottom, 24)
            
            Divider().opacity(0.2)
            
            // Details
            VStack(alignment: .leading, spacing: 10) {
                Label("Recursively scans your Music folder", systemImage: "folder.fill")
                Label("Detects BPM from audio content", systemImage: "waveform")
                Label("Stores duration and file metadata", systemImage: "clock")
                Label("You can rescan anytime from Settings", systemImage: "arrow.clockwise")
            }
            .font(.callout)
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 32)
            .padding(.vertical, 20)
            
            Divider().opacity(0.2)
            
            // Footer with buttons and checkbox
            HStack(alignment: .center) {
                Toggle(isOn: $dontShowAgain) {
                    Text("Don't show this again")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
#if os(macOS)
                .toggleStyle(.checkbox)
#endif
                .onReceive(Just(dontShowAgain)) { value in
                    UserDefaults.standard.set(value, forKey: "FreeDJ.suppressIndexPrompt")
                }
                
                Spacer()
                
                Button("Not Now") {
                    onSkip()
                }
#if os(macOS)
                .keyboardShortcut(.escape)
#endif
                
                Button("Index Library") {
                    onIndex()
                }
                .buttonStyle(.borderedProminent)
                .keyboardShortcut(.return)
            }
            .padding(.horizontal, 32)
            .padding(.vertical, 20)
        }
        .frame(width: 480)
        .background(Color(white: 0.1))
        .preferredColorScheme(.dark)
    }
}

extension Notification.Name {
    static let openFileDeckA = Notification.Name("openFileDeckA")
    static let openFileDeckB = Notification.Name("openFileDeckB")
}
