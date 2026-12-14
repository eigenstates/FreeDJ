import SwiftUI
import AVFoundation

struct FileBrowserView: View {
    @ObservedObject var deck: DeckController
    @ObservedObject var libraryIndex: AudioLibraryIndex
    @ObservedObject var playlistManager: PlaylistManager
    @Environment(\.dismiss) private var dismiss
    @ObservedObject var midiState: FileBrowserMIDIState
    var onPlaylistSelect: ((Playlist) -> Void)? = nil
    var onTrackSelect: ((URL, Double?) -> Bool)? = nil
    
    @State private var searchText = ""
    @State private var dirItems: [(name: String, url: URL, isDir: Bool, duration: TimeInterval?)] = []
    @State private var currentURL: URL = URL(fileURLWithPath: NSHomeDirectory())
    @State private var selectedIndex: Int = 0  // Track selected file/folder for MIDI
    // focusArea: 0 = file list, 1 = back button, 2 = search, 3 = close
    @State private var focusArea: Int = 0
    @FocusState private var searchFocused: Bool
    
    private let audioExts = Set(["mp3", "wav", "aiff", "aif", "flac", "aac", "m4a", "ape"])
    @State private var viewingPlaylist: Playlist? = nil
    @State private var showingPlaylistList: Bool = false
    
    // Search queries the index if available; directory browse always works
    private var isSearching: Bool { !searchText.isEmpty }
    private var indexedResults: [IndexedAudioFile] { libraryIndex.search(searchText) }
    
    // Get the currently visible list (filtered based on search/browse)
    private var currentList: [(name: String, url: URL, isDir: Bool, duration: TimeInterval?)] {
        if isSearching && !libraryIndex.files.isEmpty {
            return indexedResults.map { (name: $0.filename, url: $0.url, isDir: false, duration: $0.duration) }
        } else {
            return isSearching
                ? dirItems.filter { !$0.isDir && $0.name.lowercased().contains(searchText.lowercased()) }
                : dirItems
        }
    }
    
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
                        .foregroundStyle(focusArea == 3 ? .cyan : .gray)
                }
                .overlay(
                    RoundedRectangle(cornerRadius: 6)
                        .stroke(Color.cyan, lineWidth: 1.5)
                        .opacity(focusArea == 3 ? 1 : 0)
                )
                .shadow(color: focusArea == 3 ? Color.cyan.opacity(0.5) : Color.clear, radius: 6)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .background(Color(white: 0.08))
            
            // Search field
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass").foregroundStyle(focusArea == 2 ? .cyan : .gray)
                TextField(libraryIndex.files.isEmpty ? "Search files in this folder" : "Search entire library",
                          text: $searchText)
                    .textFieldStyle(.roundedBorder)
                    .focused($searchFocused)
                if !searchText.isEmpty {
                    Button(action: { searchText = "" }) {
                        Image(systemName: "xmark.circle.fill").foregroundStyle(.gray)
                    }
                }
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 8)
            .background(Color(white: 0.05))
            .overlay(
                RoundedRectangle(cornerRadius: 4)
                    .stroke(Color.cyan, lineWidth: 1.5)
                    .opacity(focusArea == 2 ? 1 : 0)
            )
            .shadow(color: focusArea == 2 ? Color.cyan.opacity(0.5) : Color.clear, radius: 6)
            
            if isSearching && !libraryIndex.files.isEmpty {
                // Index search results
                indexSearchResults
            } else if let playlist = viewingPlaylist {
                // Specific playlist's track list
                playlistContentsView(playlist)
            } else if showingPlaylistList {
                // Playlist directory
                playlistListView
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
            
            // Wire MIDI callbacks for file browser
            midiState.scrollCallback = { direction in
                DispatchQueue.main.async {
                    self.scrollFiles(direction: direction)
                }
            }
            midiState.selectCallback = {
                DispatchQueue.main.async {
                    self.selectCurrentFile()
                }
            }
            midiState.backCallback = {
                DispatchQueue.main.async {
                    self.handleBack()
                }
            }
        }
    }
    
    // MARK: - Playlist list (all playlists, shown when user opens the Playlists folder)

    private var playlistListView: some View {
        VStack(spacing: 0) {
            // Breadcrumb bar — back to directory
            HStack(spacing: 8) {
                Button(action: { showingPlaylistList = false }) {
                    Image(systemName: "chevron.left").font(.caption).foregroundStyle(.primary)
                }
                Image(systemName: "music.note.list").foregroundStyle(.purple)
                Text("Playlists").font(.caption).foregroundStyle(.gray)
                Spacer()
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 6)
            .background(Color(white: 0.08))

            if playlistManager.playlists.isEmpty {
                VStack(spacing: 8) {
                    Image(systemName: "music.note.list").font(.largeTitle).foregroundStyle(.gray.opacity(0.4))
                    Text("No playlists yet").foregroundStyle(.gray)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    VStack(spacing: 0) {
                        ForEach(playlistManager.playlists) { playlist in
                            rowShell(onTap: { viewingPlaylist = playlist }, isSelected: false) {
                                Image(systemName: "music.note.list")
                                    .foregroundStyle(.purple).frame(width: 16)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(playlist.name).lineLimit(1)
                                    Text("\(playlist.trackCount) track\(playlist.trackCount == 1 ? "" : "s")")
                                        .font(.caption2).foregroundStyle(.gray)
                                }
                                Spacer()
                                Image(systemName: "chevron.right").font(.caption).foregroundStyle(.gray)
                            }
                        }
                    }
                }
            }
        }
    }

    // MARK: - Playlist contents view

    private func playlistContentsView(_ playlist: Playlist) -> some View {
        VStack(spacing: 0) {
            // Breadcrumb bar — back to playlist list
            HStack(spacing: 8) {
                Button(action: { viewingPlaylist = nil }) {
                    Image(systemName: "chevron.left").font(.caption).foregroundStyle(.primary)
                }
                Image(systemName: "music.note.list").foregroundStyle(.purple)
                Text(playlist.name).font(.caption).foregroundStyle(.gray)
                Spacer()
                // Start autoplay button
                if let onSelect = onPlaylistSelect {
                    Button {
                        onSelect(playlist)
                        dismiss()
                    } label: {
                        Label("Autoplay", systemImage: "play.circle.fill")
                            .font(.caption)
                            .foregroundStyle(.green)
                    }
                }
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 6)
            .background(Color(white: 0.08))

            // Track list
            let urls = playlist.trackURLs()
            if urls.isEmpty {
                Text("No tracks in this playlist")
                    .foregroundStyle(.gray)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    VStack(spacing: 0) {
                        ForEach(urls.indices, id: \.self) { idx in
                            let url = urls[idx]
                            let exists = FileManager.default.fileExists(atPath: url.path)
                            fileRow(
                                name: url.deletingPathExtension().lastPathComponent,
                                ext: url.pathExtension.uppercased(),
                                duration: nil,
                                bpm: nil,
                                isSelected: false
                            ) {
                                guard exists else { return }
                                loadTrack(url)
                                dismiss()
                            }
                            .opacity(exists ? 1 : 0.4)
                        }
                    }
                }
            }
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
                ScrollViewReader { proxy in
                    ScrollView {
                        VStack(spacing: 0) {
                            ForEach(indexedResults.indices, id: \.self) { idx in
                                let item = indexedResults[idx]
                                let isHighlighted = idx == selectedIndex && focusArea == 0
                                
                                fileRow(
                                    name: item.filename,
                                    ext: item.url.pathExtension.uppercased(),
                                    duration: item.duration,
                                    bpm: item.bpm,
                                    isSelected: isHighlighted
                                ) {
                                    loadTrack(item.url, knownBPM: item.bpm)
                                    dismiss()
                                }
                                .id(idx)
                            }
                        }
                    }
                    .onChange(of: selectedIndex) { _ in
                        if focusArea == 0 && !indexedResults.isEmpty {
                            withAnimation {
                                proxy.scrollTo(selectedIndex, anchor: .center)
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
                Image(systemName: "chevron.left")
                    .font(.caption)
                    .foregroundStyle(focusArea == 1 ? .cyan : .primary)
            }
            .disabled(currentURL.path == rootURL.path)
            .overlay(
                RoundedRectangle(cornerRadius: 6)
                    .stroke(Color.cyan, lineWidth: 1.5)
                    .opacity(focusArea == 1 ? 1 : 0)
            )
            .shadow(color: focusArea == 1 ? Color.cyan.opacity(0.5) : Color.clear, radius: 6)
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
            let filtered = currentList
            
            if filtered.isEmpty {
                VStack(spacing: 8) {
                    Text(isSearching ? "No matches" : "No audio files here").foregroundStyle(.gray)
                    if !isSearching {
                        Text(currentURL.path).font(.caption2).foregroundStyle(.gray.opacity(0.5))
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollViewReader { proxy in
                    ScrollView {
                        VStack(spacing: 0) {
                            // Virtual "Playlists" folder — always pinned at top when browsing
                            if !isSearching {
                                rowShell(onTap: { showingPlaylistList = true }, isSelected: false) {
                                    Image(systemName: "music.note.list")
                                        .foregroundStyle(.purple).frame(width: 16)
                                    Text("Playlists")
                                    Spacer()
                                    Image(systemName: "chevron.right").font(.caption).foregroundStyle(.gray)
                                }
                            }
                            ForEach(filtered.indices, id: \.self) { idx in
                                let item = filtered[idx]
                                let isHighlighted = idx == selectedIndex && focusArea == 0
                                
                                if item.isDir {
                                    folderRow(name: item.name, isSelected: isHighlighted) {
                                        currentURL = item.url
                                        selectedIndex = 0  // Reset selection when entering folder
                                        scanDirectory()
                                    }
                                    .id(idx)
                                } else {
                                    fileRow(
                                        name: item.url.deletingPathExtension().lastPathComponent,
                                        ext: item.url.pathExtension.uppercased(),
                                        duration: item.duration,
                                        bpm: nil,
                                        isSelected: isHighlighted
                                    ) {
                                        loadTrack(item.url)
                                        dismiss()
                                    }
                                    .id(idx)
                                }
                            }
                        }
                    }
                    .onChange(of: selectedIndex) { _ in
                        if focusArea == 0 && !filtered.isEmpty {
                            withAnimation {
                                proxy.scrollTo(selectedIndex, anchor: .center)
                            }
                        }
                    }
                }
            }
        }
    }
    
    // MARK: - Row components
    private func folderRow(name: String, isSelected: Bool, onTap: @escaping () -> Void) -> some View {
        rowShell(onTap: onTap, isSelected: isSelected) {
            Image(systemName: "folder.fill").foregroundStyle(.yellow).frame(width: 16)
            Text(name).lineLimit(1)
            Spacer()
            Image(systemName: "chevron.right").font(.caption).foregroundStyle(.gray)
        }
    }
    
    private func fileRow(name: String, ext: String, duration: TimeInterval?, bpm: Double?,
                         isSelected: Bool, onTap: @escaping () -> Void) -> some View {
        rowShell(onTap: onTap, isSelected: isSelected) {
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
    private func rowShell<Content: View>(onTap: @escaping () -> Void, isSelected: Bool, @ViewBuilder content: () -> Content) -> some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) { content() }
                .padding(.horizontal, 12)
                .padding(.vertical, 10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
                .background(isSelected ? Color(white: 0.12) : Color.clear)
                .overlay(
                    RoundedRectangle(cornerRadius: 4)
                        .stroke(Color.cyan, lineWidth: 1.5)
                        .opacity(isSelected ? 1 : 0)
                )
                .shadow(color: isSelected ? Color.cyan.opacity(0.4) : Color.clear, radius: 8)
                .onTapGesture(perform: onTap)
            Divider().opacity(0.2)
        }
    }
    
    // MARK: - Helpers
    private func loadTrack(_ url: URL, knownBPM: Double? = nil) {
        if onTrackSelect?(url, knownBPM) != true {
            deck.load(url: url, knownBPM: knownBPM)
        }
    }

    private var rootURL: URL {
        #if os(iOS)
        return IOSMusicRootManager.shared.musicRootURL
        #else
        if let configured = UserDefaults.standard.url(forKey: "FreeDJ.musicRoot") {
            return configured
        }
        return FileManager.default.urls(for: .musicDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Music")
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
    
    // MARK: - MIDI Controls
    func scrollFiles(direction: Int) {
        if focusArea == 0 {
            let count = currentList.count
            guard count > 0 else { return }
            selectedIndex = max(0, min(selectedIndex + direction, count - 1))
        } else {
            // Cycle through header controls: 1=back, 2=search, 3=close
            let controls = [1, 2, 3]
            if let current = controls.firstIndex(of: focusArea) {
                let next = (current + direction + controls.count) % controls.count
                focusArea = controls[next]
                searchFocused = (focusArea == 2)  // Only show cursor when search is highlighted
            }
        }
    }
    
    func selectCurrentFile() {
        if focusArea == 0 {
            guard !currentList.isEmpty else { return }
            let item = currentList[selectedIndex]
            if item.isDir {
                currentURL = item.url
                selectedIndex = 0
                scanDirectory()
            } else {
                loadTrack(item.url)
                dismiss()
            }
        } else {
            switch focusArea {
            case 1:  // Back button
                goToParent()
                focusArea = 0
            case 2:  // Search field
                searchFocused = true
                focusArea = 0
            case 3:  // Close button
                dismiss()
            default: break
            }
        }
    }
    
    func handleBack() {
        if focusArea == 0 {
            focusArea = 1  // Move focus to back button
        } else {
            focusArea = 0  // Return focus to file list
        }
        searchFocused = false  // Clear cursor when leaving search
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
                    #if os(iOS)
                    return nil
                    #else
                    guard let af = try? AVAudioFile(forReading: item) else { return nil }
                    return Double(af.length) / af.processingFormat.sampleRate
                    #endif
                }()
                files.append((item.lastPathComponent, item, false, duration))
            }
        }
        dirItems = dirs + files
    }
}


