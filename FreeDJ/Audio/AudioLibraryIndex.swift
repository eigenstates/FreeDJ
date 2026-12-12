import Foundation

struct IndexedAudioFile: Codable, Identifiable {
    let id: String  
    let path: String
    let filename: String
    var duration: TimeInterval?
    var bpm: Double?
    let dateIndexed: Date
    
    var url: URL {
        URL(fileURLWithPath: path)
    }
}

class AudioLibraryIndex: ObservableObject {
    @Published var files: [IndexedAudioFile] = []
    @Published var isLoaded = false
    private let storageURL: URL?
    
    private var indexURL: URL {
        if let storageURL { return storageURL }
        let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("FreeDJ", isDirectory: true)
        try? FileManager.default.createDirectory(at: appSupport, withIntermediateDirectories: true)
        return appSupport.appendingPathComponent("AudioIndex.json")
    }
    
    init(storageURL: URL? = nil) {
        self.storageURL = storageURL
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
        let cached = Dictionary(self.files.map { ($0.path, $0) },
                                uniquingKeysWith: { first, _ in first })
        self.files = files.map { file in
            var result = file
            result.duration = cached[file.path]?.duration ?? file.duration
            result.bpm = cached[file.path]?.bpm ?? file.bpm
            return result
        }
        save()
    }

    func updateMetadata(for url: URL, duration: TimeInterval, bpm: Double?) {
        guard let index = files.firstIndex(where: {
            $0.url.standardizedFileURL.path == url.standardizedFileURL.path
        }) else { return }
        let updatedBPM = bpm ?? files[index].bpm
        guard files[index].duration != duration || files[index].bpm != updatedBPM else { return }
        files[index].duration = duration
        files[index].bpm = updatedBPM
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
    func setMusicRoot(_ url: URL) throws {
        let bookmark = try url.bookmarkData(options: .minimalBookmark,
                                            includingResourceValuesForKeys: nil,
                                            relativeTo: nil)
        stopAccess()
        let started = url.startAccessingSecurityScopedResource()
        UserDefaults.standard.set(bookmark, forKey: Self.bookmarkKey)
        UserDefaults.standard.set(url, forKey: Self.urlKey)
        activeURL = url
        accessStarted = started
    }

    func isSameMusicRoot(as url: URL) -> Bool {
        guard let activeURL else { return false }
        return activeURL.standardizedFileURL.resolvingSymlinksInPath().path
            == url.standardizedFileURL.resolvingSymlinksInPath().path
    }

    /// Re-establishes access after an app relaunch using the stored bookmark.
    private func restoreAccess() {
        if let data = UserDefaults.standard.data(forKey: Self.bookmarkKey) {
            var stale = false
            let url: URL
            do {
                url = try URL(resolvingBookmarkData: data,
                              options: .withoutUI,
                              relativeTo: nil,
                              bookmarkDataIsStale: &stale)
            } catch {
                print("Error restoring music folder bookmark: \(error)")
                if let fallbackURL = UserDefaults.standard.url(forKey: Self.urlKey) {
                    activeURL = fallbackURL
                    accessStarted = fallbackURL.startAccessingSecurityScopedResource()
                }
                return
            }

            activeURL = url
            accessStarted = url.startAccessingSecurityScopedResource()
            if stale {
                do {
                    let refreshed = try url.bookmarkData(options: .minimalBookmark,
                                                         includingResourceValuesForKeys: nil,
                                                         relativeTo: nil)
                    UserDefaults.standard.set(refreshed, forKey: Self.bookmarkKey)
                } catch {
                    print("Error refreshing music folder bookmark: \(error)")
                }
            }
            return
        }

        if let url = UserDefaults.standard.url(forKey: Self.urlKey) {
            activeURL = url
            accessStarted = url.startAccessingSecurityScopedResource()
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
