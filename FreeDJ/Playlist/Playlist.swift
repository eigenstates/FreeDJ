import Foundation

/// A named, ordered list of audio file path references.
struct Playlist: Codable, Identifiable, Hashable {
    var id: UUID = UUID()
    var name: String
    var tracks: [String]           // absolute POSIX paths; no audio data stored
    var createdAt: Date = Date()

    var trackCount: Int { tracks.count }

    func trackURLs() -> [URL] {
        tracks.map { URL(fileURLWithPath: $0) }
    }
}
