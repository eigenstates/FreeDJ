import Foundation
import AVFoundation

class AudioLibraryIndexer: NSObject, ObservableObject {
    @Published var isIndexing = false
    @Published var currentFile = ""
    @Published var progress: Double = 0
    @Published var totalFiles: Int = 0
    @Published var indexedFiles: Int = 0
    
    private let audioExts = Set(["mp3", "wav", "aiff", "aif", "flac", "aac", "m4a", "ape"])
    
    func startIndexing(from rootURL: URL, completion: @escaping ([IndexedAudioFile]) -> Void) {
        isIndexing = true
        progress = 0
        totalFiles = 0
        indexedFiles = 0
        currentFile = ""
        
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            guard let self = self else { return }
            
            var indexedFiles: [IndexedAudioFile] = []
            var foundFiles: [URL] = []
            
            // Step 1: Recursively find all audio files
            self.collectAudioFiles(from: rootURL, into: &foundFiles)
            
            DispatchQueue.main.async {
                self.totalFiles = foundFiles.count
            }
            
            // Step 2: Index each file
            for (idx, fileURL) in foundFiles.enumerated() {
                DispatchQueue.main.async {
                    self.currentFile = fileURL.lastPathComponent
                    self.progress = Double(idx) / Double(max(1, foundFiles.count))
                }
                
                if let indexed = self.indexFile(fileURL) {
                    indexedFiles.append(indexed)
                }
                
                DispatchQueue.main.async {
                    self.indexedFiles = indexedFiles.count
                }
            }
            
            DispatchQueue.main.async {
                self.isIndexing = false
                self.progress = 1.0
                completion(indexedFiles)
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
        // Get duration
        guard let duration = getAudioDuration(url) else { return nil }
        
        // Get BPM (this is async but we'll do it synchronously here with a timeout)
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
            let frameCount = audioFile.length
            let sampleRate = audioFile.processingFormat.sampleRate
            return Double(frameCount) / sampleRate
        } catch {
            return nil
        }
    }
    
    private func getAudioBPM(_ url: URL) -> Double? {
        do {
            let audioFile = try AVAudioFile(forReading: url)
            let buffer = AVAudioPCMBuffer(pcmFormat: audioFile.processingFormat, frameCapacity: AVAudioFrameCount(audioFile.length))
            
            guard let buffer = buffer else { return nil }
            try audioFile.read(into: buffer)
            
            // Use BPMAnalyzer to detect BPM
            if let bpm = BPMAnalyzer.analyze(buffer: buffer) {
                return bpm
            }
        } catch {
            // Silently fail; BPM detection is optional
        }
        return nil
    }
}
