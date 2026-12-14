import AVFoundation
import Foundation

@main
enum PlaylistAutoplayTests {
    static func wait(_ message: String, timeout: TimeInterval = 10, until condition: () -> Bool) {
        let deadline = Date().addingTimeInterval(timeout)
        while !condition() && Date() < deadline {
            RunLoop.main.run(until: Date().addingTimeInterval(0.01))
        }
        precondition(condition(), message)
    }

    static func makeTrack(_ url: URL, seconds: Double) throws {
        let format = AVAudioFormat(standardFormatWithSampleRate: 44100, channels: 2)!
        let file = try AVAudioFile(forWriting: url, settings: format.settings)
        let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 4410)!
        buffer.frameLength = 4410
        for _ in 0..<Int(seconds * 10) { try file.write(from: buffer) }
    }

    static func main() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("FreeDJ-autoplay-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let urls = ["A", "B", "C", "D", "Extra", "Short"].map { root.appendingPathComponent("\($0).wav") }
        for url in urls.dropLast() { try makeTrack(url, seconds: 20) }
        try makeTrack(urls[5], seconds: 1)

        let defaults = UserDefaults.standard
        let startKey = "FreeDJ.crossfadeStartBefore"
        let durationKey = "FreeDJ.crossfadeDuration"
        let oldStart = defaults.object(forKey: startKey)
        let oldDuration = defaults.object(forKey: durationKey)
        defer {
            defaults.set(oldStart, forKey: startKey)
            defaults.set(oldDuration, forKey: durationKey)
        }
        defaults.set(10.0, forKey: startKey)
        defaults.set(0.1, forKey: durationKey)

        let engine = AudioEngine()
        let autoplay = PlaylistAutoplayController(audioEngine: engine)
        autoplay.activate(playlist: Playlist(name: "Test", tracks: urls.prefix(4).map(\.path)))
        wait("First playlist track must start") { engine.deckA.isPlaying }
        engine.deckA.currentPosition = 2
        wait("Next playlist track should preload") { engine.deckB.loadedFileURL == urls[1] }
        precondition(autoplay.enqueueManualTrack(urls[2]))
        precondition(engine.deckA.isPlaying && engine.deckA.loadedFileURL == urls[0],
                     "Selecting a manual track must not replace the playing deck")
        wait("Manual selection should replace the preload") { engine.deckB.loadedFileURL == urls[2] }
        engine.crossfader = 0.3
        engine.deckA.currentPosition = 11
        wait("Manual selection must play despite a moved crossfader") {
            engine.deckB.isPlaying && autoplay.currentIndex == 2 && engine.crossfader > 0.99
        }

        precondition(autoplay.enqueueManualTrack(urls[4]))
        engine.deckB.currentPosition = 11
        wait("Extra manual track must play next") {
            engine.deckA.isPlaying && engine.deckA.loadedFileURL == urls[4] && engine.crossfader < -0.99
        }
        engine.deckA.currentPosition = 11
        wait("Autoplay must resume at the first unplayed playlist entry") {
            engine.deckB.isPlaying && engine.deckB.loadedFileURL == urls[1] && autoplay.currentIndex == 1
        }
        wait("Transition to first unplayed entry should finish") { engine.crossfader > 0.99 }
        engine.crossfader = -1
        engine.deckB.currentPosition = 11
        wait("Already-crossfaded handoff must start the next unplayed entry") {
            engine.deckA.isPlaying && engine.deckA.loadedFileURL == urls[3] && autoplay.currentIndex == 3
        }
        autoplay.deactivate()
        engine.deckA.pause()
        engine.deckB.pause()

        defaults.set(0.1, forKey: startKey)
        autoplay.activate(playlist: Playlist(name: "Natural completion", tracks: [urls[5].path, urls[1].path]))
        wait("Short track must start") { engine.deckA.isPlaying && engine.deckA.loadedFileURL == urls[5] }
        wait("Natural completion must advance without a final position update") {
            engine.deckB.isPlaying && engine.deckB.loadedFileURL == urls[1] && autoplay.currentIndex == 1
        }
        autoplay.deactivate()
        engine.deckA.pause()
        engine.deckB.pause()

        defaults.set(10.0, forKey: startKey)
        defaults.set(2.0, forKey: durationKey)
        autoplay.activate(playlist: Playlist(name: "Short incoming", tracks: [urls[0].path, urls[5].path, urls[1].path]))
        wait("First track must start again") { engine.deckA.isPlaying && engine.deckA.loadedFileURL == urls[0] }
        engine.deckA.currentPosition = 11
        wait("A short incoming song must not stall autoplay during a long crossfade") {
            engine.deckA.isPlaying && engine.deckA.loadedFileURL == urls[1] && autoplay.currentIndex == 2
        }
        autoplay.deactivate()
        engine.deckA.pause()
        engine.deckB.pause()

        defaults.set(10.0, forKey: startKey)
        let long = root.appendingPathComponent("Long.wav")
        try makeTrack(long, seconds: 60)
        defaults.set(0.1, forKey: durationKey)
        autoplay.activate(playlist: Playlist(name: "Idle deck load", tracks: [long.path, urls[1].path]))
        wait("Idle-deck test track must start") { engine.deckA.isPlaying && engine.deckA.loadedFileURL == long }
        precondition(autoplay.enqueueManualTrack(urls[4], onDeckA: false))
        wait("Selecting a song for the idle deck must load it there immediately") {
            engine.deckB.loadedFileURL == urls[4] && !engine.deckB.isLoading
        }
        precondition(engine.deckA.isPlaying && engine.deckA.loadedFileURL == long)
        engine.deckA.currentPosition = 51
        wait("Song loaded on the idle deck must play next") {
            engine.deckB.isPlaying && engine.deckB.loadedFileURL == urls[4] && engine.crossfader > 0.99
        }
        engine.deckB.currentPosition = 11
        wait("Playlist must resume after the idle-deck song") {
            engine.deckA.isPlaying && engine.deckA.loadedFileURL == urls[1] && autoplay.currentIndex == 1
        }
        autoplay.deactivate()
        engine.deckA.pause()
        engine.deckB.pause()

        autoplay.activate(playlist: Playlist(name: "Restart", tracks: [long.path, urls[1].path, urls[2].path, urls[3].path]))
        wait("Restart test track must start") { engine.deckA.isPlaying && engine.deckA.loadedFileURL == long }
        autoplay.deactivate()
        precondition(engine.deckA.isPlaying && engine.deckA.loadedFileURL == long,
                     "Stopping autoplay must not stop the playing track")
        autoplay.activate(playlist: Playlist(name: "From track", tracks: [urls[1].path, urls[2].path, urls[3].path]),
                          startIndex: 1)
        precondition(autoplay.isActive && engine.deckA.isPlaying && engine.deckA.loadedFileURL == long,
                     "Starting a playlist from a track must not interrupt the playing track")
        engine.deckA.currentPosition = 51
        wait("Playlist must continue from the selected track after the current track") {
            engine.deckB.isPlaying && engine.deckB.loadedFileURL == urls[2] && autoplay.currentIndex == 1
        }
        engine.deckB.currentPosition = 11
        wait("Playlist must continue after the selected track") {
            engine.deckA.isPlaying && engine.deckA.loadedFileURL == urls[3] && autoplay.currentIndex == 2
        }
        autoplay.deactivate()
        engine.deckA.pause()
        engine.deckB.pause()

        let missing = root.appendingPathComponent("Missing.wav")
        autoplay.activate(playlist: Playlist(name: "Missing file", tracks: [missing.path]))
        wait("Load failures must stop autoplay and report the error") { autoplay.errorMessage != nil }
        precondition(!autoplay.isActive)
        print("PASS: mixer interaction, manual queue, first-unplayed order, completion, short tracks, and load errors")
    }
}
