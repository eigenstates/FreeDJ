import SwiftUI

struct LibraryIndexingView: View {
    @ObservedObject var indexer: AudioLibraryIndexer
    var onComplete: ([IndexedAudioFile]) -> Void
    
    var body: some View {
        VStack(spacing: 20) {
            Text("Indexing Music Library")
                .font(.headline)
            
            VStack(spacing: 12) {
                ProgressView(value: indexer.progress)
                    .tint(.cyan)
                
                HStack {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Current File")
                            .font(.caption)
                            .foregroundStyle(.gray)
                        Text(indexer.currentFile.isEmpty ? "Starting..." : indexer.currentFile)
                            .font(.caption2)
                            .lineLimit(2)
                            .truncationMode(.middle)
                    }
                    Spacer()
                    VStack(alignment: .trailing, spacing: 4) {
                        Text("Progress")
                            .font(.caption)
                            .foregroundStyle(.gray)
                        Text("\(indexer.indexedFiles)/\(indexer.totalFiles)")
                            .font(.caption2)
                    }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(Color(white: 0.08))
                .cornerRadius(6)
            }
            
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass.circle")
                    .foregroundStyle(.cyan)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Building Index")
                        .font(.caption)
                        .fontWeight(.medium)
                    Text("BPM and duration will be analyzed")
                        .font(.caption2)
                        .foregroundStyle(.gray)
                }
                Spacer()
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(Color(white: 0.05))
            .cornerRadius(6)
            
            Spacer()
        }
        .padding(24)
        .frame(minHeight: 280)
        .frame(maxWidth: .infinity)
        .background(Color(white: 0.04))
        .cornerRadius(12)
        #if os(macOS)
        .onReceive(Timer.publish(every: 0.1, on: .main, in: .common).autoconnect()) { _ in
            // Monitor isIndexing changes
        }
        #endif
    }
}

struct SettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @StateObject private var mapper = ControlMapper()
    @ObservedObject var libraryIndex: AudioLibraryIndex
    @StateObject private var indexer = AudioLibraryIndexer()
    
    @State private var showIndexing = false

    var body: some View {
        NavigationStack {
            Form {
#if os(macOS)
                Section("Music Library") {
                    HStack {
                        let root = UserDefaults.standard.url(forKey: "FreeDJ.musicRoot")?.path ?? "~/Music"
                        Text(root)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                            .truncationMode(.head)
                        Spacer()
                        Button("Change…") { chooseMusicFolder() }
                    }
                    
                    HStack {
                        Text("Indexed Files")
                        Spacer()
                        Text("\(libraryIndex.files.count)")
                            .foregroundStyle(.cyan)
                    }
                    
                    Button(action: startRescan) {
                        HStack {
                            if indexer.isIndexing {
                                ProgressView()
                                    .scaleEffect(0.8, anchor: .center)
                            } else {
                                Image(systemName: "arrow.clockwise")
                            }
                            Text(indexer.isIndexing ? "Rescanning..." : "Rescan Library")
                        }
                    }
                    .disabled(indexer.isIndexing)
                }
#endif
#if os(iOS)
                Section("Music Library") {
                    Text("Music files are loaded from your Documents folder or via the Files app browser.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    
                    HStack {
                        Text("Indexed Files")
                        Spacer()
                        Text("\(libraryIndex.files.count)")
                            .foregroundStyle(.cyan)
                    }
                    
                    Button(action: startRescan) {
                        HStack {
                            if indexer.isIndexing {
                                ProgressView()
                                    .scaleEffect(0.8, anchor: .center)
                            } else {
                                Image(systemName: "arrow.clockwise")
                            }
                            Text(indexer.isIndexing ? "Rescanning..." : "Rescan Library")
                        }
                    }
                    .disabled(indexer.isIndexing)
                }
#endif
                Section("Controls") {
                    Button("Reset All Mappings to Defaults", role: .destructive) {
                        mapper.resetToDefaults()
                    }
                }

                Section("About") {
                    LabeledContent("Version", value: appVersion)
                    LabeledContent("Build",   value: buildNumber)
                }
            }
            .navigationTitle("Settings")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
            .sheet(isPresented: $showIndexing) {
                LibraryIndexingView(indexer: indexer) { indexedFiles in
                    libraryIndex.update(with: indexedFiles)
                    UserDefaults.standard.set(true, forKey: "FreeDJ.libraryIndexed")
                    showIndexing = false
                }
                .interactiveDismissDisabled(indexer.isIndexing)
            }
        }
        .preferredColorScheme(.dark)
#if os(macOS)
        .frame(minWidth: 400, minHeight: 300)
#endif
    }
    
    private func startRescan() {
        showIndexing = true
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
            libraryIndex.update(with: indexedFiles)
            showIndexing = false
        }
    }

    private var appVersion: String {
        Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0"
    }
    private var buildNumber: String {
        Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "1"
    }

#if os(macOS)
    private func chooseMusicFolder() {
        let panel = NSOpenPanel()
        panel.canChooseFiles       = false
        panel.canChooseDirectories = true
        panel.begin { response in
            if response == .OK, let url = panel.url {
                UserDefaults.standard.set(url, forKey: "FreeDJ.musicRoot")
            }
        }
    }
#endif
}
