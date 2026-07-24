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
