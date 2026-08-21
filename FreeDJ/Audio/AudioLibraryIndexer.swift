import Foundation
import AVFoundation

class AudioLibraryIndexer: NSObject, ObservableObject {
    @Published var isIndexing = false
    @Published var currentFile = ""
    @Published var progress: Double = 0
    @Published var totalFiles: Int = 0
    @Published var indexedFiles: Int = 0

    private let audioExts = Set(["mp3", "wav", "aiff", "aif", "flac", "aac", "m4a", "ape"])

    /// Indexes audio files under `rootURL`.
    /// - Parameter existing: Previously indexed files — already-known paths are skipped.
    func startIndexing(from rootURL: URL, existing: [IndexedAudioFile] = [], completion: @escaping ([IndexedAudioFile]) -> Void) {
        isIndexing = true
        progress = 0
        totalFiles = 0
        indexedFiles = 0
        currentFile = ""

        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            guard let self = self else { return }

            // Step 1: Find all audio files on disk
            var foundFiles: [URL] = []
            self.collectAudioFiles(from: rootURL, into: &foundFiles)

            // Step 2: Determine which files still exist and which are new
            let existingByPath = Dictionary(uniqueKeysWithValues: existing.map { ($0.path, $0) })
            let newFiles = foundFiles.filter { existingByPath[$0.path] == nil }
            let retained = foundFiles.compactMap { existingByPath[$0.path] }   // keep only still-present existing entries

            DispatchQueue.main.async {
                self.totalFiles = newFiles.count
            }

            // Step 3: Index new files in parallel
            let lock = NSLock()
            var newIndexed: [IndexedAudioFile] = []
            var processedCount = 0

            DispatchQueue.concurrentPerform(iterations: newFiles.count) { idx in
                let fileURL = newFiles[idx]

                DispatchQueue.main.async {
                    self.currentFile = fileURL.lastPathComponent
                }

                if let indexed = self.indexFile(fileURL) {
                    lock.lock()
                    newIndexed.append(indexed)
                    processedCount += 1
                    let done = processedCount
                    lock.unlock()

                    DispatchQueue.main.async {
                        self.indexedFiles = done
                        self.progress = Double(done) / Double(max(1, newFiles.count))
                    }
                }
            }

            let combined = retained + newIndexed

            DispatchQueue.main.async {
                self.isIndexing = false
                self.progress = 1.0
                completion(combined)
            }
        }
    }

    private func collectAudioFiles(from url: URL, into files: inout [URL]) {
        guard let enumerator = FileManager.default.enumerator(
            at: url,
            includingPropertiesForKeys: [.isDirectoryKey],
            options: [.skipsHiddenFiles, .skipsPackageDescendants]
        ) else { return }

        for case let fileURL as URL in enumerator {
            let ext = fileURL.pathExtension.lowercased()
            if audioExts.contains(ext) {
                files.append(fileURL)
            }
        }
    }

    private func indexFile(_ url: URL) -> IndexedAudioFile? {
        guard let duration = getAudioDuration(url) else { return nil }
        let bpm = getAudioBPM(url)
        return IndexedAudioFile(
            id: url.path,
            path: url.path,
            filename: url.deletingPathExtension().lastPathComponent,
            duration: duration,
            bpm: bpm,
            dateIndexed: Date()
        )
    }

    private func getAudioDuration(_ url: URL) -> TimeInterval? {
        do {
            let audioFile = try AVAudioFile(forReading: url)
            return Double(audioFile.length) / audioFile.processingFormat.sampleRate
        } catch {
            return nil
        }
    }

    private func getAudioBPM(_ url: URL) -> Double? {
        // Fast path: read BPM from embedded metadata (ID3 / iTunes tags)
        if let bpm = getBPMFromMetadata(url) { return bpm }

        // Slow path: audio analysis — cap at 60 s to avoid reading whole file
        do {
            let audioFile = try AVAudioFile(forReading: url)
            let sampleRate = audioFile.processingFormat.sampleRate
            let maxFrames = AVAudioFrameCount(min(audioFile.length, Int64(sampleRate * 60)))
            guard let buffer = AVAudioPCMBuffer(pcmFormat: audioFile.processingFormat, frameCapacity: maxFrames) else { return nil }
            try audioFile.read(into: buffer, frameCount: maxFrames)
            return BPMAnalyzer.analyze(buffer: buffer)
        } catch {
            return nil
        }
    }

    /// Attempts to read BPM from the file's embedded tags without decoding audio.
    private func getBPMFromMetadata(_ url: URL) -> Double? {
        let asset = AVURLAsset(url: url, options: [AVURLAssetPreferPreciseDurationAndTimingKey: false])

        // iTunes / M4A tag
        let iTunesItems = AVMetadataItem.metadataItems(
            from: asset.metadata,
            withKey: AVMetadataKey.iTunesMetadataKeyBeatsPerMin,
            keySpace: .iTunes
        )
        if let val = iTunesItems.first?.numberValue?.doubleValue, val >= 60, val <= 200 { return val }

        // ID3 TBPM frame
        let id3Items = AVMetadataItem.metadataItems(
            from: asset.metadata,
            withKey: "TBPM",
            keySpace: .id3
        )
        if let str = id3Items.first?.stringValue, let val = Double(str), val >= 60, val <= 200 { return val }

        return nil
    }
}
