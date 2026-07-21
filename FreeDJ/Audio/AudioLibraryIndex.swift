import Foundation

struct IndexedAudioFile: Codable, Identifiable {
    let id: String  // Use file path as unique ID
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
    
    private let indexFileName = "FreeDJ_AudioIndex.xml"
    private var indexURL: URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent(indexFileName)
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
            let decoder = XMLDecoder()
            let wrapper = try decoder.decode(IndexWrapper.self, from: data)
            self.files = wrapper.files
            self.isLoaded = true
        } catch {
            print("Error loading index: \(error)")
            isLoaded = true
        }
    }
    
    func save() {
        do {
            let wrapper = IndexWrapper(files: files)
            let encoder = XMLEncoder()
            let data = try encoder.encode(wrapper)
            try data.write(to: indexURL, options: .atomic)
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

private struct IndexWrapper: Codable {
    let files: [IndexedAudioFile]
    
    enum CodingKeys: String, CodingKey {
        case files = "file"
    }
    
    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(files, forKey: .files)
    }
    
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        files = try container.decode([IndexedAudioFile].self, forKey: .files)
    }
    
    init(files: [IndexedAudioFile]) {
        self.files = files
    }
}
