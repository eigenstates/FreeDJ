import Foundation

struct IndexedAudioFile: Codable, Identifiable {
    let id: String  
    let path: String
    let filename: String
    let duration: TimeInterval
    var bpm: Double?
    let dateIndexed: Date
    
    var url: URL {
        URL(fileURLWithPath: path)
    }
}

class AudioLibraryIndex: ObservableObject {
    @Published var files: [IndexedAudioFile] = []
    @Published var isLoaded = false
    
    private var indexURL: URL {
        let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("FreeDJ", isDirectory: true)
        try? FileManager.default.createDirectory(at: appSupport, withIntermediateDirectories: true)
        return appSupport.appendingPathComponent("AudioIndex.json")
    }
    
    init() {
        load()
    }
    
    func load() {
        guard FileManager.default.fileExists(atPath: indexURL.path) else {
            isLoaded = true
            return
        }
        
        do {
            let data = try Data(contentsOf: indexURL)
            let decoder = JSONDecoder()
            self.files = try decoder.decode([IndexedAudioFile].self, from: data)
            self.isLoaded = true
        } catch {
            print("Error loading index: \(error)")
            isLoaded = true
        }
    }
    
    func save() {
        do {
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            let data = try encoder.encode(files)
            try data.write(to: indexURL, options: [.atomic])
        } catch {
            print("Error saving index: \(error)")
        }
    }
    
    func search(_ query: String) -> [IndexedAudioFile] {
        guard !query.isEmpty else { return files }
        let lowercased = query.lowercased()
        return files.filter { $0.filename.lowercased().contains(lowercased) }
            .sorted { $0.filename.lowercased() < $1.filename.lowercased() }
    }
    
    func update(with files: [IndexedAudioFile]) {
        self.files = files
        save()
    }
    
    func clear() {
        files = []
        try? FileManager.default.removeItem(at: indexURL)
    }
}

// MARK: - iOS Music Root (security-scoped bookmark manager)
#if os(iOS)
/// Manages persistent access to a user-chosen music folder outside the app
/// sandbox on iOS using security-scoped bookmarks.
final class IOSMusicRootManager {
    static let shared = IOSMusicRootManager()

    private static let bookmarkKey = "FreeDJ.musicRootBookmark"
    private static let urlKey      = "FreeDJ.musicRoot"

    private(set) var activeURL: URL?
    private var accessStarted = false

    private init() { restoreAccess() }

    /// The current music root. Returns the user-chosen folder if available,
    /// otherwise falls back to Documents/FreeDJ Library.
    var musicRootURL: URL {
        if let url = activeURL { return url }
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first!
        let root = docs.appendingPathComponent("FreeDJ Library", isDirectory: true)
        try? FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        return root
    }

    /// Call this when the user picks a new folder from the document picker.
    /// The URL must be the one returned by `.fileImporter` / `UIDocumentPickerViewController`.
    func setMusicRoot(_ url: URL) {
        stopAccess()
        let started = url.startAccessingSecurityScopedResource()
        if let data = try? url.bookmarkData(options: .minimalBookmark,
                                             includingResourceValuesForKeys: nil,
                                             relativeTo: nil) {
            UserDefaults.standard.set(data, forKey: Self.bookmarkKey)
        }
        UserDefaults.standard.set(url, forKey: Self.urlKey)
        activeURL = url
        accessStarted = started
    }

    /// Re-establishes access after an app relaunch using the stored bookmark.
    private func restoreAccess() {
        guard let data = UserDefaults.standard.data(forKey: Self.bookmarkKey) else { return }
        var stale = false
        guard let url = try? URL(resolvingBookmarkData: data,
                                  options: .withoutUI,
                                  relativeTo: nil,
                                  bookmarkDataIsStale: &stale) else { return }
        let started = url.startAccessingSecurityScopedResource()
        activeURL = url
        accessStarted = started
        if stale {
            // Refresh the bookmark while we have access
            if let refreshed = try? url.bookmarkData(options: .minimalBookmark,
                                                      includingResourceValuesForKeys: nil,
                                                      relativeTo: nil) {
                UserDefaults.standard.set(refreshed, forKey: Self.bookmarkKey)
            }
        }
    }

    private func stopAccess() {
        if accessStarted, let url = activeURL {
            url.stopAccessingSecurityScopedResource()
        }
        activeURL = nil
        accessStarted = false
    }

    deinit { stopAccess() }
}
#endif
