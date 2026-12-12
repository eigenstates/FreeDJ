import Foundation
import Combine
import AVFoundation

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

    enum GenerationError: LocalizedError {
        case invalidLimit
        case invalidDuration(String)

        var errorDescription: String? {
            switch self {
            case .invalidLimit:
                return "Enter a positive number of tracks."
            case .invalidDuration(let filename):
                return "Unable to determine the duration of \(filename). Check that the file is accessible and try again."
            }
        }
    }

    /// Picks unique paths, excluding same-named recordings within one second of each other.
    /// May read file headers; call off the main thread when durations are not cached.
    static func randomTrackPaths(
        from library: [IndexedAudioFile], limit: Int,
        durationReader: (URL) throws -> TimeInterval = { url in
            let file = try AVAudioFile(forReading: url)
            return Double(file.length) / file.processingFormat.sampleRate
        }
    ) throws -> [String] {
        guard limit > 0 else { throw GenerationError.invalidLimit }
        let nameCounts = Dictionary(grouping: library, by: { $0.filename.lowercased() })
            .mapValues(\.count)
        var selectedDurations: [String: [TimeInterval]] = [:]
        var seenPaths = Set<String>()
        var tracks: [String] = []
        for file in library.shuffled() {
            let path = file.url.standardizedFileURL.path
            guard seenPaths.insert(path).inserted else { continue }
            let name = file.filename.lowercased()
            if nameCounts[name, default: 0] > 1 {
                let duration = try file.duration ?? durationReader(file.url)
                guard duration.isFinite, duration > 0 else {
                    throw GenerationError.invalidDuration(file.url.lastPathComponent)
                }
                if selectedDurations[name, default: []].contains(where: { abs($0 - duration) <= 1 }) {
                    continue
                }
                selectedDurations[name, default: []].append(duration)
            }
            tracks.append(file.path)
            if tracks.count == limit { break }
        }
        return tracks
    }

    /// Creates and saves up to `limit` unique randomly chosen recordings.
    @discardableResult
    func randomPlaylist(name: String, from library: [IndexedAudioFile], limit: Int) throws -> Playlist {
        let tracks = try Self.randomTrackPaths(from: library, limit: limit)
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
