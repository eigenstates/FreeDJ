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
    @StateObject private var indexer = AudioLibraryIndexer()
    @StateObject private var midiManager = MIDIInputManager()
    
    @State private var showLibraryScanFlow = false
#if os(iOS)
    @State private var showBrowserA = false
    @State private var showBrowserB = false
    @State private var showSettings = false
#endif
    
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
                        onComplete: { indexedFiles in
                            if let files = indexedFiles {
                                libraryIndex.update(with: files)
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
        // iOS: landscape-only DJ interface
        ZStack {
            Color(white: 0.12).ignoresSafeArea()
            
            HStack(spacing: 4) {
                // LEFT DECK
                VStack(spacing: 2) {
                    Text("DECK A")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundStyle(.cyan)
                    
                    Spacer()
                    
                    Button("📁 Load") { }
                        .font(.system(size: 10))
                        .padding(6)
                        .background(Color(white: 0.15))
                        .cornerRadius(4)
                    
                    HStack(spacing: 4) {
                        Button("▶") { audioEngine.deckA.togglePlayPause() }
                            .font(.system(size: 12, weight: .bold))
                            .frame(width: 28, height: 28)
                            .background(Color(red: 0.17, green: 0.5, blue: 1.0))
                            .foregroundStyle(.white)
                            .cornerRadius(4)
                        
                        Button("🎧") { audioEngine.deckA.isCueActive.toggle() }
                            .font(.system(size: 12))
                            .frame(width: 28, height: 28)
                            .background(Color(white: 0.15))
                            .foregroundStyle(.white)
                            .cornerRadius(4)
                        
                        Button("⏮") { audioEngine.deckA.rewindToBeginning() }
                            .font(.system(size: 12))
                            .frame(width: 28, height: 28)
                            .background(Color(white: 0.15))
                            .foregroundStyle(.white)
                            .cornerRadius(4)
                    }
                }
                .padding(4)
                .background(Color(white: 0.08))
                .cornerRadius(4)
                
                // MASTER SECTION
                VStack(spacing: 4) {
                    HStack(spacing: 4) {
                        Button("L") { showBrowserA = true }.padding(4).background(Color(white: 0.1)).cornerRadius(3).font(.system(size: 10))
                        Button("R") { showBrowserB = true }.padding(4).background(Color(white: 0.1)).cornerRadius(3).font(.system(size: 10))
                        Spacer()
                        Button("⚙") { showSettings = true }.padding(4).background(Color(white: 0.1)).cornerRadius(3).font(.system(size: 10))
                    }
                    .padding(4)
                    .background(Color(white: 0.06))
                    .cornerRadius(4)
                    
                    VStack(spacing: 2) {
                        Text("MASTER").font(.system(size: 9, weight: .bold)).foregroundStyle(.white)
                        Slider(value: Binding(get: { audioEngine.masterVolume }, set: { audioEngine.masterVolume = $0 }), in: 0...1)
                            .tint(.cyan)
                    }
                    .padding(4)
                    .background(Color(white: 0.06))
                    .cornerRadius(4)
                    
                    VStack(spacing: 2) {
                        Text("CROSSFADER").font(.system(size: 9, weight: .bold)).foregroundStyle(.cyan)
                        Slider(value: Binding(get: { audioEngine.crossfader }, set: { audioEngine.crossfader = $0 }), in: -1...1)
                            .tint(.cyan)
                        HStack {
                            Text("A").font(.system(size: 8)).foregroundStyle(.cyan)
                            Spacer()
                            Text("B").font(.system(size: 8)).foregroundStyle(.orange)
                        }
                    }
                    .padding(4)
                    .background(Color(white: 0.06))
                    .cornerRadius(4)
                    
                    Spacer()
                }
                .frame(maxWidth: 80)
                
                // RIGHT DECK
                VStack(spacing: 2) {
                    Text("DECK B")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundStyle(.orange)
                    
                    Spacer()
                    
                    Button("📁 Load") { }
                        .font(.system(size: 10))
                        .padding(6)
                        .background(Color(white: 0.15))
                        .cornerRadius(4)
                    
                    HStack(spacing: 4) {
                        Button("▶") { audioEngine.deckB.togglePlayPause() }
                            .font(.system(size: 12, weight: .bold))
                            .frame(width: 28, height: 28)
                            .background(Color(red: 1.0, green: 0.5, blue: 0.0))
                            .foregroundStyle(.white)
                            .cornerRadius(4)
                        
                        Button("🎧") { audioEngine.deckB.isCueActive.toggle() }
                            .font(.system(size: 12))
                            .frame(width: 28, height: 28)
                            .background(Color(white: 0.15))
                            .foregroundStyle(.white)
                            .cornerRadius(4)
                        
                        Button("⏮") { audioEngine.deckB.rewindToBeginning() }
                            .font(.system(size: 12))
                            .frame(width: 28, height: 28)
                            .background(Color(white: 0.15))
                            .foregroundStyle(.white)
                            .cornerRadius(4)
                    }
                }
                .padding(4)
                .background(Color(white: 0.08))
                .cornerRadius(4)
            }
            .padding(4)
        }
        .preferredColorScheme(.dark)
        .sheet(isPresented: $showLibraryScanFlow) {
            LibraryScanFlowView(indexer: indexer, onComplete: { indexedFiles in
                if let files = indexedFiles {
                    libraryIndex.update(with: files)
                }
                showLibraryScanFlow = false
            })
        }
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
        guard !suppressed else { return }
        
        // If index already exists, don't show prompt
        let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("FreeDJ")
        let indexURL = appSupport.appendingPathComponent("AudioIndex.json")
        guard !FileManager.default.fileExists(atPath: indexURL.path) else { return }
        
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) {
            showLibraryScanFlow = true
        }
    }
}

// Single sheet that manages prompt → indexing state internally, no dismiss/re-present needed
struct LibraryScanFlowView: View {
    @ObservedObject var indexer: AudioLibraryIndexer
    var onComplete: ([IndexedAudioFile]?) -> Void
    
    @State private var phase: Phase = .prompt
    @State private var dontShowAgain = false
    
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
        .interactiveDismissDisabled(phase == .indexing && indexer.isIndexing)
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
                Text("FreeDJ can scan your Music folder to build a searchable library with BPM and duration metadata.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 380)
            }
            .padding(.top, 32)
            .padding(.horizontal, 32)
            .padding(.bottom, 24)
            
            Divider().opacity(0.2)
            
            VStack(alignment: .leading, spacing: 10) {
                Label("Recursively scans your Music folder", systemImage: "folder.fill")
                Label("Detects BPM from a short audio sample", systemImage: "waveform")
                Label("Stores duration and file metadata", systemImage: "clock")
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
        }
        .padding(24)
        .frame(minHeight: 280)
    }
    
    private func startIndexing() {
        phase = .indexing
        let musicURL: URL
        if let configured = UserDefaults.standard.url(forKey: "FreeDJ.musicRoot") {
            musicURL = configured
        } else {
            #if os(macOS)
            musicURL = FileManager.default.urls(for: .musicDirectory, in: .userDomainMask).first
                ?? URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Music")
            #else
            musicURL = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first!
            #endif
        }
        indexer.startIndexing(from: musicURL) { indexedFiles in
            onComplete(indexedFiles)
        }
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
