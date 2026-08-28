import Foundation
import Combine

/// Manages all playlists: CRUD, persistence, random generation, and text export.
/// Playlists are stored as `.fjpl` JSON files in Application Support/FreeDJ/Playlists/.
final class PlaylistManager: ObservableObject {
    static let shared = PlaylistManager()

    @Published var playlists: [Playlist] = []

    // MARK: - Storage directory

    private let playlistDir: URL = {
        let appSupport = FileManager.default
            .urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        let dir = appSupport.appendingPathComponent("FreeDJ/Playlists", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }()

    init() { load() }

    // MARK: - CRUD

    @discardableResult
    func create(name: String, tracks: [String] = []) -> Playlist {
        let p = Playlist(name: name, tracks: tracks)
        playlists.append(p)
        save(p)
        return p
    }

    func update(_ playlist: Playlist) {
        guard let idx = playlists.firstIndex(where: { $0.id == playlist.id }) else { return }
        playlists[idx] = playlist
        save(playlist)
    }

    func delete(_ playlist: Playlist) {
        playlists.removeAll { $0.id == playlist.id }
        try? FileManager.default.removeItem(at: fileURL(for: playlist))
    }

    // MARK: - Favorites

    private let favoritesName = "Favorites"

    func isFavorite(_ url: URL) -> Bool {
        guard let fav = playlists.first(where: { $0.name == favoritesName }) else { return false }
        return fav.tracks.contains(url.path)
    }

    func toggleFavorite(_ url: URL) {
        if var fav = playlists.first(where: { $0.name == favoritesName }) {
            if fav.tracks.contains(url.path) {
                fav.tracks.removeAll { $0 == url.path }
            } else {
                fav.tracks.append(url.path)
            }
            update(fav)
        } else {
            create(name: favoritesName, tracks: [url.path])
        }
    }

    // MARK: - Random generator

    /// Creates and saves a playlist of up to `limit` tracks randomly drawn from `library`.
    @discardableResult
    func randomPlaylist(name: String, from library: [IndexedAudioFile], limit: Int) -> Playlist {
        let tracks = Array(library.shuffled().prefix(limit)).map { $0.path }
        return create(name: name, tracks: tracks)
    }

    // MARK: - Text export
    // Returns a URL to a temporary .txt file. Caller presents an NSSavePanel / fileExporter.

    func exportTextFile(for playlist: Playlist) -> URL? {
        let content = playlist.tracks.joined(separator: "\n")
        let tmp = FileManager.default.temporaryDirectory
            .appendingPathComponent(playlist.name.isEmpty ? "playlist" : playlist.name)
            .appendingPathExtension("txt")
        do {
            try content.write(to: tmp, atomically: true, encoding: .utf8)
            return tmp
        } catch {
            return nil
        }
    }

    // MARK: - Persistence

    private func fileURL(for playlist: Playlist) -> URL {
        playlistDir.appendingPathComponent("\(playlist.id.uuidString).fjpl")
    }

    private func save(_ playlist: Playlist) {
        guard let data = try? JSONEncoder().encode(playlist) else { return }
        try? data.write(to: fileURL(for: playlist))
    }

    private func load() {
        guard let files = try? FileManager.default.contentsOfDirectory(
            at: playlistDir, includingPropertiesForKeys: nil
        ) else { return }
        let decoder = JSONDecoder()
        playlists = files
            .filter { $0.pathExtension == "fjpl" }
            .compactMap { try? decoder.decode(Playlist.self, from: Data(contentsOf: $0)) }
            .sorted { $0.createdAt < $1.createdAt }
    }
}
