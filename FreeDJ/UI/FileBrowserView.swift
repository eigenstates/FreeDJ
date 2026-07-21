import SwiftUI
import AVFoundation

struct FileBrowserView: View {
    @ObservedObject var deck: DeckController
    @ObservedObject var libraryIndex: AudioLibraryIndex
    @Environment(\..dismiss) private var dismiss
    
    @State private var searchText = ""
    @State private var dirItems: [(name: String, url: URL, isDir: Bool, duration: TimeInterval?)] = []
    @State private var currentURL: URL = URL(fileURLWithPath: NSHomeDirectory())
    
    private let audioExts = Set(["mp3", "wav", "aiff", "aif", "flac", "aac", "m4a", "ape"])
    
    // Search queries the index if available; directory browse always works
    private var isSearching: Bool { !searchText.isEmpty }
    private var indexedResults: [IndexedAudioFile] { libraryIndex.search(searchText) }
    
    var body: some View {
        VStack(spacing: 0) {
            // Header
            HStack(spacing: 12) {
                Text("Select Audio File")
                    .font(.headline)
                Spacer()
                Button(action: { dismiss() }) {
                    Image(systemName: "xmark.circle.fill")
                        .font(.title3)
                        .foregroundStyle(.gray)
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .background(Color(white: 0.08))
            
            // Search field
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass").foregroundStyle(.gray)
                TextField(libraryIndex.files.isEmpty ? "Search files in this folder" : "Search entire library",
                          text: $searchText)
                    .textFieldStyle(.roundedBorder)
                if !searchText.isEmpty {
                    Button(action: { searchText = "" }) {
                        Image(systemName: "xmark.circle.fill").foregroundStyle(.gray)
                    }
                }
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 8)
            .background(Color(white: 0.05))
            
            if isSearching && !libraryIndex.files.isEmpty {
                // Index search results
                indexSearchResults
            } else {
                // Directory browser (always available)
                if !isSearching {
                    breadcrumb
                }
                directoryListing
            }
        }
        .onAppear {
            currentURL = rootURL
            scanDirectory()
        }
    }
    
    // MARK: - Index search results
    private var indexSearchResults: some View {
        Group {
            if indexedResults.isEmpty {
                VStack(spacing: 8) {
                    Text("No matches found").foregroundStyle(.gray)
                    Text("\"\(searchText)\" not in library")
                        .font(.caption).foregroundStyle(.gray.opacity(0.6))
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    VStack(spacing: 0) {
                        ForEach(indexedResults) { item in
                            fileRow(
                                name: item.filename,
                                ext: item.url.pathExtension.uppercased(),
                                duration: item.duration,
                                bpm: item.bpm
                            ) {
                                deck.load(url: item.url)
                                dismiss()
                            }
                        }
                    }
                }
            }
        }
    }
    
    // MARK: - Directory browser
    private var breadcrumb: some View {
        HStack(spacing: 8) {
            Button(action: goToParent) {
                Image(systemName: "chevron.left").font(.caption)
            }
            .disabled(currentURL.path == rootURL.path)
            Text(currentURL.lastPathComponent)
                .font(.caption).foregroundStyle(.gray)
            Spacer()
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
        .background(Color(white: 0.08))
    }
    
    private var directoryListing: some View {
        Group {
            let filtered = isSearching
                ? dirItems.filter { !$0.isDir && $0.name.lowercased().contains(searchText.lowercased()) }
                : dirItems
            
            if filtered.isEmpty {
                VStack(spacing: 8) {
                    Text(isSearching ? "No matches" : "No audio files here").foregroundStyle(.gray)
                    if !isSearching {
                        Text(currentURL.path).font(.caption2).foregroundStyle(.gray.opacity(0.5))
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    VStack(spacing: 0) {
                        ForEach(filtered, id: \.url) { item in
                            if item.isDir {
                                folderRow(name: item.name) {
                                    currentURL = item.url
                                    scanDirectory()
                                }
                            } else {
                                fileRow(
                                    name: item.url.deletingPathExtension().lastPathComponent,
                                    ext: item.url.pathExtension.uppercased(),
                                    duration: item.duration,
                                    bpm: nil
                                ) {
                                    deck.load(url: item.url)
                                    dismiss()
                                }
                            }
                        }
                    }
                }
            }
        }
    }
    
    // MARK: - Row components
    private func folderRow(name: String, onTap: @escaping () -> Void) -> some View {
        rowShell(onTap: onTap) {
            Image(systemName: "folder.fill").foregroundStyle(.yellow).frame(width: 16)
            Text(name).lineLimit(1)
            Spacer()
            Image(systemName: "chevron.right").font(.caption).foregroundStyle(.gray)
        }
    }
    
    private func fileRow(name: String, ext: String, duration: TimeInterval?, bpm: Double?,
                         onTap: @escaping () -> Void) -> some View {
        rowShell(onTap: onTap) {
            Image(systemName: "music.note").foregroundStyle(.cyan).frame(width: 16)
            VStack(alignment: .leading, spacing: 2) {
                Text(name).lineLimit(1)
                HStack(spacing: 8) {
                    Text(ext).font(.caption2).foregroundStyle(.gray)
                    if let d = duration {
                        Text(formatDuration(d)).font(.caption2).foregroundStyle(.gray.opacity(0.7))
                    }
                    if let b = bpm {
                        Text(String(format: "%.0f BPM", b)).font(.caption2).foregroundStyle(.cyan.opacity(0.8))
                    }
                }
            }
            Spacer()
        }
    }
    
    @ViewBuilder
    private func rowShell<Content: View>(onTap: @escaping () -> Void, @ViewBuilder content: () -> Content) -> some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) { content() }
                .padding(.horizontal, 12)
                .padding(.vertical, 10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
                .onTapGesture(perform: onTap)
            Divider().opacity(0.2)
        }
    }
    
    // MARK: - Helpers
    private var rootURL: URL {
        if let configured = UserDefaults.standard.url(forKey: "FreeDJ.musicRoot") {
            return configured
        }
        #if os(macOS)
        return FileManager.default.urls(for: .musicDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Music")
        #else
        return FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first!
        #endif
    }
    
    private func goToParent() {
        guard currentURL.path != rootURL.path else { return }
        currentURL = currentURL.deletingLastPathComponent()
        scanDirectory()
    }
    
    private func formatDuration(_ seconds: TimeInterval) -> String {
        String(format: "%d:%02d", Int(seconds) / 60, Int(seconds) % 60)
    }
    
    private func scanDirectory() {
        var dirs: [(name: String, url: URL, isDir: Bool, duration: TimeInterval?)] = []
        var files: [(name: String, url: URL, isDir: Bool, duration: TimeInterval?)] = []
        guard let contents = try? FileManager.default.contentsOfDirectory(
            at: currentURL, includingPropertiesForKeys: [.isDirectoryKey],
            options: [.skipsHiddenFiles]
        ) else { dirItems = []; return }
        
        for item in contents.sorted(by: { $0.lastPathComponent.lowercased() < $1.lastPathComponent.lowercased() }) {
            var isDir: ObjCBool = false
            FileManager.default.fileExists(atPath: item.path, isDirectory: &isDir)
            if isDir.boolValue {
                dirs.append((item.lastPathComponent, item, true, nil))
            } else if audioExts.contains(item.pathExtension.lowercased()) {
                let duration: TimeInterval? = {
                    // Check index first (free lookup), else read from file
                    if let indexed = libraryIndex.files.first(where: { $0.path == item.path }) {
                        return indexed.duration
                    }
                    guard let af = try? AVAudioFile(forReading: item) else { return nil }
                    return Double(af.length) / af.processingFormat.sampleRate
                }()
                files.append((item.lastPathComponent, item, false, duration))
            }
        }
        dirItems = dirs + files
    }
}


