import AVFoundation
import Foundation

@main
enum DiscoveryFirstTests {
    static func wait(until condition: () -> Bool) {
        let deadline = Date().addingTimeInterval(10)
        while !condition() && Date() < deadline {
            RunLoop.main.run(until: Date().addingTimeInterval(0.01))
        }
        precondition(condition(), "Timed out waiting for completion")
    }

    static func main() throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("FreeDJ-discovery-tests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }

        // Invalid audio contents prove discovery does not attempt audio decoding.
        for index in 0..<205 {
            try Data().write(to: root.appendingPathComponent("Track \(index).mp3"))
        }
        let path = root.appendingPathComponent("Track 0.mp3").path
        let cached = IndexedAudioFile(id: path, path: path, filename: "Track 0",
                                      duration: 123, bpm: 120, dateIndexed: Date())
        let legacy = """
        [{"id":"legacy","path":"/music/legacy.mp3","filename":"Legacy","duration":180,"bpm":128,"dateIndexed":0}]
        """
        let legacyFiles = try JSONDecoder().decode([IndexedAudioFile].self, from: Data(legacy.utf8))
        precondition(legacyFiles.first?.duration == 180)
        precondition(legacyFiles.first?.bpm == 128)
        let cacheURL = root.appendingPathComponent("AudioIndex.json")
        try Data(legacy.utf8).write(to: cacheURL)
        let library = AudioLibraryIndex(storageURL: cacheURL)
        precondition(library.files.count == 1)
        precondition(library.search("leg").first?.duration == 180)
        let legacyURL = library.files[0].url
        let originalSnapshot = library.files
        library.updateMetadata(for: legacyURL, duration: 181, bpm: nil)
        precondition(library.files[0].bpm == 128, "Loading without BPM must preserve cached BPM")
        library.update(with: originalSnapshot)
        precondition(library.files[0].duration == 181, "Stale discovery must not overwrite deck metadata")
        let reloaded = AudioLibraryIndex(storageURL: cacheURL)
        precondition(reloaded.files[0].duration == 181)
        precondition(reloaded.files[0].bpm == 128)
        let unseen = IndexedAudioFile(id: "unseen", path: root.appendingPathComponent("Removed.mp3").path,
                                       filename: "Removed", duration: 99, bpm: 90, dateIndexed: Date())
        let indexer = AudioLibraryIndexer()
        var batches: [Int] = []
        var result: [IndexedAudioFile]?
        indexer.startIndexing(from: root, existing: [cached, unseen], onBatch: { files in
            precondition(result == nil, "Batch must arrive before completion")
            precondition(files.contains(where: { $0.id == unseen.id }),
                         "Checkpoints must retain cached entries until a successful full scan")
            batches.append(files.count)
        }) { result = $0 }
        wait { result != nil }
        precondition(!batches.isEmpty)
        precondition(result?.count == 205)
        precondition(result?.first(where: { $0.path == path })?.bpm == 120)
        precondition(result?.first(where: { $0.path == path })?.duration == 123)
        precondition(result?.filter { $0.duration == nil }.count == 204)
        precondition(indexer.errorMessage == nil)

        let encoded = try JSONEncoder().encode(result!)
        let restored = try JSONDecoder().decode([IndexedAudioFile].self, from: encoded)
        precondition(restored.count == 205)
        precondition(restored.filter { $0.duration == nil }.count == 204)

        let missing = root.appendingPathComponent("Missing", isDirectory: true)
        var failedResult: [IndexedAudioFile]?
        indexer.startIndexing(from: missing, existing: [cached]) { failedResult = $0 }
        wait { failedResult != nil }
        precondition(failedResult?.count == 1, "Access failure must retain cached tracks")
        precondition(indexer.errorMessage != nil)

        func track(_ filename: String, duration: TimeInterval?) -> IndexedAudioFile {
            let url = root.appendingPathComponent(filename)
            return IndexedAudioFile(id: url.path, path: url.path,
                                    filename: url.deletingPathExtension().lastPathComponent,
                                    duration: duration, bpm: nil, dateIndexed: Date())
        }
        let duplicateA = track("Same Song.mp3", duration: 180)
        let duplicateB = track("same song.flac", duration: 181)
        let longerVersion = track("Same Song.wav", duration: 185)
        let otherSong = track("Other Song.mp3", duration: 180)
        let unknownUnique = track("Unique Song.mp3", duration: nil)
        let candidates = [duplicateA, duplicateB, longerVersion, otherSong, unknownUnique, duplicateA]
        for _ in 0..<20 {
            let paths = try PlaylistManager.randomTrackPaths(from: candidates, limit: 20) { _ in
                preconditionFailure("Known durations and unique names must not require file access")
            }
            precondition(paths.count == 4, "Duplicates must be excluded before applying the limit")
            precondition(Set(paths).count == 4)
            precondition(paths.contains(duplicateA.path) != paths.contains(duplicateB.path))
            precondition(paths.contains(longerVersion.path), "Same name with different duration is not a duplicate")
            precondition(paths.contains(otherSong.path), "Same duration with different name is not a duplicate")
            precondition(paths.contains(unknownUnique.path))
            let limited = try PlaylistManager.randomTrackPaths(from: candidates, limit: 3)
            precondition(limited.count == 3)
        }
        let uncached = [track("Uncached.mp3", duration: nil), track("Uncached.flac", duration: nil)]
        var durationReads = 0
        let uncachedPaths = try PlaylistManager.randomTrackPaths(from: uncached, limit: 20) { url in
            durationReads += 1
            return url.pathExtension == "mp3" ? 180 : 180.8
        }
        precondition(uncachedPaths.count == 1)
        precondition(durationReads == 2, "Uncached same-name durations must be checked")
        let justOutsideTolerance = [
            track("Boundary.mp3", duration: 180),
            track("Boundary.flac", duration: 181.01)
        ]
        let boundaryPaths = try PlaylistManager.randomTrackPaths(from: justOutsideTolerance, limit: 20)
        precondition(boundaryPaths.count == 2, "Differences above one second must remain distinct")
        enum TestError: Error { case unreadable }
        do {
            _ = try PlaylistManager.randomTrackPaths(from: uncached, limit: 20) { _ in
                throw TestError.unreadable
            }
            preconditionFailure("Unreadable durations must surface an error")
        } catch TestError.unreadable {}
        do {
            _ = try PlaylistManager.randomTrackPaths(from: candidates, limit: 0)
            preconditionFailure("A nonpositive limit must surface an error")
        } catch PlaylistManager.GenerationError.invalidLimit {}

        let format = AVAudioFormat(standardFormatWithSampleRate: 44100, channels: 1)!
        let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 44100)!
        buffer.frameLength = 44100
        let audioURL = root.appendingPathComponent("Playable.wav")
        do {
            let writer = try AVAudioFile(forWriting: audioURL, settings: format.settings)
            try writer.write(from: buffer)
        }

        let deck = DeckController(id: .a)
        var ready = false
        deck.onMetadataLoaded = { url, duration, _ in
            guard !ready else { return }
            precondition(url == audioURL)
            precondition(abs(duration - 1) < 0.01)
            precondition(!deck.isLoading)
            precondition(deck.loadedFileURL == audioURL)
            precondition(deck.waveformPeaks.isEmpty, "Ready must precede waveform analysis")
            ready = true
        }
        // The first request must not publish stale readiness after replacement.
        deck.load(url: root.appendingPathComponent("Track 0.mp3"))
        deck.load(url: audioURL, knownBPM: 120)
        wait { ready }
        wait { !deck.waveformPeaks.isEmpty }
        precondition(deck.loadedFileURL == audioURL)
        precondition(deck.detectedBPM == 120)
        UserDefaults.standard.removeObject(forKey: "FreeDJ.discoveryPending")
        print("PASS: discovery, legacy cache, access failure, playlist deduplication, and early deck readiness")
    }
}
