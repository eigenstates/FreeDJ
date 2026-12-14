import SwiftUI

/// Full playlist CRUD UI: list, create, edit, delete, random generate, export.
struct PlaylistManagerView: View {
    @ObservedObject var manager: PlaylistManager
    @ObservedObject var libraryIndex: AudioLibraryIndex
    @ObservedObject var autoplay: PlaylistAutoplayController
    /// Starts autoplay of the playlist at the given track index.
    var onSelect: ((Playlist, Int) -> Void)? = nil

    @Environment(\.dismiss) private var dismiss
    @State private var openPlaylistID: UUID?
    @State private var didShowPlayingPlaylist = false
    @State private var showCreate = false
    @State private var editingPlaylist: Playlist? = nil
    @State private var showDeleteConfirm: Playlist? = nil

    private var openPlaylist: Playlist? {
        guard let openPlaylistID else { return nil }
        return manager.playlists.first { $0.id == openPlaylistID }
            ?? autoplay.playlist.flatMap { $0.id == openPlaylistID ? $0 : nil }
    }

    private func isPlaying(_ playlist: Playlist) -> Bool {
        autoplay.isActive && autoplay.playlist?.id == playlist.id
    }

    var body: some View {
        Group {
            if let playlist = openPlaylist {
                contentsView(playlist)
            } else {
                listView
            }
        }
        .onAppear {
            guard !didShowPlayingPlaylist else { return }
            didShowPlayingPlaylist = true
            if autoplay.isActive { openPlaylistID = autoplay.playlist?.id }
        }
    }

    private var listView: some View {
        VStack(spacing: 0) {
            // Header
            HStack {
                Text("Playlists")
                    .font(.headline)
                Spacer()
                Button {
                    showCreate = true
                } label: {
                    Label("New", systemImage: "plus")
                        .font(.caption)
                }
                Button { dismiss() } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(.gray)
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .background(Color(white: 0.08))

            if manager.playlists.isEmpty {
                VStack(spacing: 8) {
                    Image(systemName: "music.note.list")
                        .font(.largeTitle)
                        .foregroundStyle(.gray.opacity(0.4))
                    Text("No playlists yet")
                        .foregroundStyle(.gray)
                    Text("Tap + to create one")
                        .font(.caption)
                        .foregroundStyle(.gray.opacity(0.6))
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                List {
                    ForEach(manager.playlists) { playlist in
                        playlistRow(playlist)
                            .listRowBackground(Color(white: 0.06))
                    }
                    .onDelete { indexSet in
                        indexSet.forEach { showDeleteConfirm = manager.playlists[$0] }
                    }
                }
                .listStyle(.plain)
            }
        }
        .sheet(isPresented: $showCreate) {
            PlaylistEditView(
                manager: manager,
                libraryIndex: libraryIndex,
                playlist: nil
            )
        }
        .sheet(item: $editingPlaylist) { playlist in
            PlaylistEditView(
                manager: manager,
                libraryIndex: libraryIndex,
                playlist: playlist
            )
        }
        .alert("Delete Playlist", isPresented: Binding(
            get: { showDeleteConfirm != nil },
            set: { if !$0 { showDeleteConfirm = nil } }
        )) {
            Button("Delete", role: .destructive) {
                if let p = showDeleteConfirm { manager.delete(p) }
                showDeleteConfirm = nil
            }
            Button("Cancel", role: .cancel) { showDeleteConfirm = nil }
        } message: {
            Text("Delete \"\(showDeleteConfirm?.name ?? "")\"? This cannot be undone.")
        }
    }

    // MARK: - Row

    private func playlistRow(_ playlist: Playlist) -> some View {
        HStack(spacing: 12) {
            Image(systemName: "music.note.list")
                .foregroundStyle(.purple)
                .frame(width: 20)

            VStack(alignment: .leading, spacing: 2) {
                Text(playlist.name)
                    .lineLimit(1)
                Text("\(playlist.trackCount) track\(playlist.trackCount == 1 ? "" : "s")")
                    .font(.caption2)
                    .foregroundStyle(.gray)
            }

            Spacer()

            // Export button
            Button {
                exportPlaylist(playlist)
            } label: {
                Image(systemName: "arrow.up.doc")
                    .font(.caption)
                    .foregroundStyle(.gray)
            }
            .buttonStyle(.plain)

            // Edit button
            Button {
                editingPlaylist = playlist
            } label: {
                Image(systemName: "pencil")
                    .font(.caption)
                    .foregroundStyle(.gray)
            }
            .buttonStyle(.plain)

            playStopButton(playlist)
        }
        .padding(.vertical, 6)
        .contentShape(Rectangle())
        .onTapGesture { openPlaylistID = playlist.id }
    }

    @ViewBuilder
    private func playStopButton(_ playlist: Playlist) -> some View {
        if isPlaying(playlist) {
            Button {
                autoplay.deactivate()
            } label: {
                Image(systemName: "stop.circle.fill")
                    .font(.title3)
                    .foregroundStyle(.red)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Stop playlist autoplay")
        } else if let onSelect, !playlist.tracks.isEmpty {
            Button {
                onSelect(playlist, 0)
            } label: {
                Image(systemName: "play.circle.fill")
                    .font(.title3)
                    .foregroundStyle(.green)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Play playlist")
        }
    }

    // MARK: - Contents

    private func contentsView(_ playlist: Playlist) -> some View {
        let playing = isPlaying(playlist)
        return VStack(spacing: 0) {
            HStack(spacing: 10) {
                Button {
                    openPlaylistID = nil
                } label: {
                    Image(systemName: "chevron.left")
                }
                .buttonStyle(.plain)
                .accessibilityLabel("All playlists")
                VStack(alignment: .leading, spacing: 2) {
                    Text(playlist.name)
                        .font(.headline)
                        .lineLimit(1)
                    Text(playing ? "Playing" : "\(playlist.trackCount) track\(playlist.trackCount == 1 ? "" : "s")")
                        .font(.caption2)
                        .foregroundStyle(playing ? .green : .gray)
                }
                Spacer()
                playStopButton(playlist)
                Button { dismiss() } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(.gray)
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .background(Color(white: 0.08))

            List {
                ForEach(Array(playlist.tracks.enumerated()), id: \.offset) { index, path in
                    let isCurrent = playing && autoplay.currentIndex == index
                    Button {
                        onSelect?(playlist, index)
                    } label: {
                        HStack(spacing: 10) {
                            Text("\(index + 1).")
                                .font(.caption2)
                                .foregroundStyle(.gray)
                                .frame(width: 28, alignment: .trailing)
                            Text(URL(fileURLWithPath: path).deletingPathExtension().lastPathComponent)
                                .lineLimit(1)
                                .foregroundStyle(isCurrent ? .green : .primary)
                            Spacer()
                            Image(systemName: isCurrent ? "speaker.wave.2.fill" : "play.fill")
                                .font(.caption)
                                .foregroundStyle(isCurrent ? .green : .gray)
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .disabled(onSelect == nil)
                    .accessibilityLabel("Play from \(URL(fileURLWithPath: path).deletingPathExtension().lastPathComponent)")
                    .listRowBackground(Color(white: 0.06))
                }
            }
            .listStyle(.plain)
        }
    }

    // MARK: - Export

    private func exportPlaylist(_ playlist: Playlist) {
        guard let tmpURL = manager.exportTextFile(for: playlist) else { return }
        #if os(macOS)
        let panel = NSSavePanel()
        panel.nameFieldStringValue = "\(playlist.name).txt"
        panel.allowedContentTypes = [.plainText]
        panel.begin { response in
            guard response == .OK, let dest = panel.url else { return }
            try? FileManager.default.copyItem(at: tmpURL, to: dest)
        }
        #else
        // iOS: fileExporter handled in the calling view via .fileExporter modifier
        #endif
    }
}

// MARK: - PlaylistEditView

/// Create or edit a playlist: rename, reorder/remove tracks, add from browser, random fill.
struct PlaylistEditView: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject var manager: PlaylistManager
    @ObservedObject var libraryIndex: AudioLibraryIndex
    private var library: [IndexedAudioFile] { libraryIndex.files }
    var playlist: Playlist?        // nil = creating new

    @State private var name: String = ""
    @State private var tracks: [String] = []
    @State private var showRandomOptions = false
    @State private var showSongPicker = false
    @State private var randomLimit: String = ""
    @State private var didInitialize = false
    @State private var isGenerating = false
    @State private var generationError: String?

    var body: some View {
        NavigationStack {
            Form {
                Section("Name") {
                    TextField("Playlist name", text: $name)
                }

                Section("Add Songs") {
                    Button {
                        showSongPicker = true
                    } label: {
                        Label("Select Songs…", systemImage: "music.note.list")
                    }
                    .disabled(library.isEmpty)
                    if library.isEmpty {
                        Text("Choose a music folder in Settings to find songs.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }

                Section("Generate") {
                    Button {
                        showRandomOptions = true
                    } label: {
                        if isGenerating {
                            HStack {
                                ProgressView()
                                Text("Generating Playlist...")
                            }
                        } else {
                            Label("Generate Automatically…", systemImage: "shuffle")
                        }
                    }
                    .disabled(library.isEmpty || isGenerating)
                }

                Section("Tracks (\(tracks.count))") {
                    if tracks.isEmpty {
                        Text("No tracks added yet")
                            .foregroundStyle(.gray)
                            .font(.caption)
                    } else {
                        ForEach(Array(tracks.enumerated()), id: \.offset) { idx, path in
                            HStack {
                                Text("\(idx + 1).")
                                    .font(.caption2)
                                    .foregroundStyle(.gray)
                                    .frame(width: 24, alignment: .trailing)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(URL(fileURLWithPath: path)
                                            .deletingPathExtension()
                                            .lastPathComponent)
                                        .lineLimit(1)
                                    Text(URL(fileURLWithPath: path)
                                            .pathExtension.uppercased())
                                        .font(.caption2)
                                        .foregroundStyle(.gray)
                                }
                            }
                        }
                        .onDelete { tracks.remove(atOffsets: $0) }
                        .onMove { tracks.move(fromOffsets: $0, toOffset: $1) }
                    }
                }
            }
            .navigationTitle(playlist == nil ? "New Playlist" : "Edit Playlist")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { save() }
                        .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty || isGenerating)
                }
                #if os(iOS)
                ToolbarItem(placement: .navigationBarTrailing) {
                    EditButton()
                }
                #endif
            }
        }
        .sheet(isPresented: $showSongPicker) {
            PlaylistTrackPickerView(libraryIndex: libraryIndex, tracks: $tracks)
        }
        .onAppear {
            guard !didInitialize else { return }
            didInitialize = true
            name = playlist?.name ?? ""
            tracks = playlist?.tracks ?? []
            randomLimit = "\(UserDefaults.standard.integer(forKey: "FreeDJ.maxRandomPlaylistSize").nonZero ?? 20)"
        }
        .alert("Random Playlist", isPresented: $showRandomOptions) {
            TextField("Max tracks", text: $randomLimit)
                #if os(iOS)
                .keyboardType(.numberPad)
                #endif
            Button("Fill") { fillRandom() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("How many tracks? (Library has \(library.count) files)")
        }
        .alert("Unable to Generate Playlist", isPresented: Binding(
            get: { generationError != nil },
            set: { if !$0 { generationError = nil } }
        )) {
            Button("OK") { generationError = nil }
        } message: {
            Text(generationError ?? "")
        }
    }

    private func fillRandom() {
        guard let limit = Int(randomLimit.trimmingCharacters(in: .whitespaces)), limit > 0 else {
            generationError = PlaylistManager.GenerationError.invalidLimit.localizedDescription
            return
        }
        UserDefaults.standard.set(limit, forKey: "FreeDJ.maxRandomPlaylistSize")
        let availableFiles = library
        isGenerating = true
        DispatchQueue.global(qos: .userInitiated).async {
            let result = Result {
                try PlaylistManager.randomTrackPaths(from: availableFiles, limit: limit)
            }
            DispatchQueue.main.async {
                isGenerating = false
                switch result {
                case .success(let paths):
                    tracks = paths
                case .failure(let error):
                    generationError = error.localizedDescription
                }
            }
        }
    }

    private func save() {
        let trimmedName = name.trimmingCharacters(in: .whitespaces)
        if var existing = playlist {
            existing.name = trimmedName
            existing.tracks = tracks
            manager.update(existing)
        } else {
            manager.create(name: trimmedName, tracks: tracks)
        }
        dismiss()
    }
}

private struct PlaylistTrackPickerView: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject var libraryIndex: AudioLibraryIndex
    @Binding var tracks: [String]
    @State private var searchText = ""

    private var filteredFiles: [IndexedAudioFile] {
        let library = libraryIndex.files
        let files = searchText.isEmpty
            ? library
            : library.filter { $0.filename.localizedCaseInsensitiveContains(searchText) }
        return files.sorted {
            $0.filename.localizedCaseInsensitiveCompare($1.filename) == .orderedAscending
        }
    }

    var body: some View {
        NavigationStack {
            List(filteredFiles) { file in
                let isSelected = tracks.contains(file.path)
                Button {
                    toggle(file.path)
                } label: {
                    HStack {
                        Text(file.filename)
                            .lineLimit(1)
                        Spacer()
                        Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                            .foregroundStyle(isSelected ? Color.accentColor : Color.secondary)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
            .searchable(text: $searchText, prompt: "Search songs")
            .navigationTitle("Select Songs")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }

    private func toggle(_ path: String) {
        if let index = tracks.firstIndex(of: path) {
            tracks.remove(at: index)
        } else {
            tracks.append(path)
        }
    }
}

// MARK: - Int helpers

private extension Int {
    var nonZero: Int? { self == 0 ? nil : self }
}
