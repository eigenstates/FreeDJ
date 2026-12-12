import Foundation
import Combine

/// Discovers tracks without decoding audio. Duration and BPM are read when a deck loads a track.
class AudioLibraryIndexer: NSObject, ObservableObject {
    static let shared = AudioLibraryIndexer()

    @Published var isIndexing = false
    @Published var currentFile = ""
    @Published var progress: Double = 0
    @Published var totalFiles: Int = 0
    @Published var indexedFiles: Int = 0
    @Published var errorMessage: String?

    private let audioExts = Set(["mp3", "wav", "aiff", "aif", "flac", "aac", "m4a", "ape"])

    func startIndexing(from rootURL: URL, existing: [IndexedAudioFile] = [],
                       onBatch: (([IndexedAudioFile]) -> Void)? = nil,
                       completion: @escaping ([IndexedAudioFile]) -> Void) {
        guard !isIndexing else { return }
        isIndexing = true
        progress = 0
        totalFiles = 0
        indexedFiles = 0
        currentFile = ""
        errorMessage = nil
        UserDefaults.standard.set(true, forKey: "FreeDJ.discoveryPending")

        DispatchQueue.global(qos: .utility).async {
            var scanError: Error?
            let enumerator = FileManager.default.enumerator(
                at: rootURL,
                includingPropertiesForKeys: [.isRegularFileKey],
                options: [.skipsHiddenFiles, .skipsPackageDescendants],
                errorHandler: { _, error in
                    scanError = error
                    return false
                }
            )
            guard let enumerator else {
                DispatchQueue.main.async {
                    self.errorMessage = "Unable to read the music folder. Choose it again in Settings."
                    self.isIndexing = false
                    completion(existing)
                }
                return
            }

            let existingByPath = Dictionary(existing.map {
                ($0.url.standardizedFileURL.path, $0)
            }, uniquingKeysWith: { first, _ in first })
            var discovered: [IndexedAudioFile] = []
            var discoveredPaths = Set<String>()
            var lastPublication = Date.distantPast
            for case let url as URL in enumerator {
                guard self.audioExts.contains(url.pathExtension.lowercased()) else { continue }
                do {
                    guard try url.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile == true else {
                        continue
                    }
                } catch {
                    scanError = error
                    break
                }
                let path = url.standardizedFileURL.path
                discoveredPaths.insert(path)
                discovered.append(existingByPath[path] ?? IndexedAudioFile(
                    id: path, path: path,
                    filename: url.deletingPathExtension().lastPathComponent,
                    duration: nil, bpm: nil, dateIndexed: Date()
                ))
                if discovered.count.isMultiple(of: 100),
                   Date().timeIntervalSince(lastPublication) >= 1 {
                    lastPublication = Date()
                    let count = discovered.count
                    // A checkpoint must not remove cached tracks still awaiting discovery.
                    let snapshot = discovered + existing.filter {
                        !discoveredPaths.contains($0.url.standardizedFileURL.path)
                    }
                    DispatchQueue.main.async {
                        self.currentFile = url.lastPathComponent
                        self.indexedFiles = count
                        onBatch?(snapshot)
                    }
                }
            }

            let message = scanError?.localizedDescription
            // Keep cached entries when access fails partway through a folder.
            let result: [IndexedAudioFile]
            if message != nil {
                result = discovered + existing.filter {
                    !discoveredPaths.contains($0.url.standardizedFileURL.path)
                }
            } else {
                result = discovered
            }
            DispatchQueue.main.async {
                self.errorMessage = message
                self.totalFiles = result.count
                self.indexedFiles = result.count
                self.progress = 1
                self.isIndexing = false
                completion(result)
                UserDefaults.standard.set(message != nil, forKey: "FreeDJ.discoveryPending")
            }
        }
    }
}
