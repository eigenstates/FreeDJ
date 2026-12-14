import Foundation
import Combine

/// Plays playlist entries in order, inserting manually selected tracks before the next entry.
final class PlaylistAutoplayController: ObservableObject {
    @Published private(set) var isActive = false
    @Published private(set) var currentIndex = 0
    @Published private(set) var playlist: Playlist?
    @Published var errorMessage: String?

    private struct Track {
        let url: URL
        let knownBPM: Double?
        let playlistIndex: Int?
        let isManual: Bool
    }

    private weak var audioEngine: AudioEngine?
    private var monitoring = Set<AnyCancellable>()
    private var loadCancellable: AnyCancellable?
    private var crossfadeTimerCancellable: AnyCancellable?
    private var incomingCompletionCancellable: AnyCancellable?
    private var pendingManual: [(url: URL, bpm: Double?)] = []
    private var playedIndices = Set<Int>()
    private var currentDeckIsA = true
    private var preloadTriggered = false
    private var thresholdReached = false
    private var activeEnded = false
    private var transitioning = false
    private var loadedNextURL: URL?
    private var loadGeneration = UUID()

    private let preloadLeadTime: Double = 30

    private var crossfadeStartBefore: Double {
        let value = UserDefaults.standard.double(forKey: "FreeDJ.crossfadeStartBefore")
        return value > 0 ? value : 10
    }
    private var crossfadeDuration: Double {
        let value = UserDefaults.standard.double(forKey: "FreeDJ.crossfadeDuration")
        return value > 0 ? value : 5
    }

    init(audioEngine: AudioEngine) {
        self.audioEngine = audioEngine
    }

    /// Starts autoplay at `startIndex`. A track that is already playing keeps playing and
    /// the playlist continues from `startIndex` when it ends.
    func activate(playlist: Playlist, startIndex: Int = 0) {
        guard playlist.tracks.indices.contains(startIndex), let engine = audioEngine else { return }
        deactivate()
        errorMessage = nil
        self.playlist = playlist
        isActive = true
        playedIndices = Set(0..<startIndex)
        currentIndex = -1
        if engine.deckA.isPlaying || engine.deckB.isPlaying {
            if engine.deckA.isPlaying && engine.deckB.isPlaying {
                currentDeckIsA = engine.crossfader <= 0
            } else {
                currentDeckIsA = engine.deckA.isPlaying
            }
            startMonitoring()
        } else {
            currentDeckIsA = true
            engine.crossfader = -1
            let first = Track(url: URL(fileURLWithPath: playlist.tracks[startIndex]), knownBPM: nil,
                              playlistIndex: startIndex, isManual: false)
            load(first, on: engine.deckA) { [weak self] in
                guard let self, self.isActive else { return }
                engine.deckA.play()
                guard engine.deckA.isPlaying else {
                    self.fail("Could not start \(first.url.lastPathComponent).")
                    return
                }
                self.markPlayed(first)
                self.startMonitoring()
            }
        }
    }

    func deactivate() {
        isActive = false
        monitoring.removeAll()
        loadCancellable?.cancel()
        loadCancellable = nil
        crossfadeTimerCancellable?.cancel()
        crossfadeTimerCancellable = nil
        incomingCompletionCancellable?.cancel()
        incomingCompletionCancellable = nil
        loadGeneration = UUID()
        pendingManual.removeAll()
        playedIndices.removeAll()
        resetTransition()
    }

    /// Returns false when normal deck loading should be used instead.
    @discardableResult
    func enqueueManualTrack(_ url: URL, knownBPM: Double? = nil, onDeckA: Bool? = nil) -> Bool {
        guard isActive else { return false }
        if let onDeckA, onDeckA != currentDeckIsA, !transitioning, let engine = audioEngine {
            // Selected for the idle deck: load it there now and play it next.
            pendingManual.insert((url, knownBPM), at: 0)
            guard let track = nextTrack() else { return true }
            let standby = onDeckA ? engine.deckA : engine.deckB
            preloadTriggered = true
            loadedNextURL = nil
            load(track, on: standby) { [weak self] in
                guard let self else { return }
                self.loadedNextURL = track.url.standardizedFileURL
                if self.thresholdReached || self.activeEnded { self.beginNextTrackWhenReady() }
            }
            return true
        }
        pendingManual.append((url, knownBPM))
        if !transitioning && preloadTriggered {
            prepareNextTrack()
        }
        if !transitioning && thresholdReached {
            beginNextTrackWhenReady()
        }
        return true
    }

    private func nextTrack() -> Track? {
        guard let playlist else { return nil }
        if let manual = pendingManual.first {
            let path = manual.url.standardizedFileURL.path
            let index = playlist.tracks.indices.first {
                !playedIndices.contains($0) &&
                URL(fileURLWithPath: playlist.tracks[$0]).standardizedFileURL.path == path
            }
            return Track(url: manual.url, knownBPM: manual.bpm, playlistIndex: index, isManual: true)
        }
        guard let index = playlist.tracks.indices.first(where: { !playedIndices.contains($0) }) else {
            return nil
        }
        return Track(url: URL(fileURLWithPath: playlist.tracks[index]), knownBPM: nil,
                     playlistIndex: index, isManual: false)
    }

    private func markPlayed(_ track: Track) {
        if track.isManual { pendingManual.removeFirst() }
        if let index = track.playlistIndex {
            playedIndices.insert(index)
            currentIndex = index
        }
    }

    private func startMonitoring() {
        guard let engine = audioEngine else { return }
        monitoring.removeAll()
        let deck = currentDeckIsA ? engine.deckA : engine.deckB
        deck.$currentPosition
            .receive(on: DispatchQueue.main)
            .sink { [weak self, weak deck] position in
                guard let self, let deck else { return }
                self.checkThreshold(position: position, deck: deck)
            }
            .store(in: &monitoring)
        deck.$playbackCompletionCount
            .dropFirst()
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in self?.currentTrackEnded() }
            .store(in: &monitoring)
    }

    private func checkThreshold(position: Double, deck: DeckController) {
        guard isActive, deck.duration > 0, deck.isPlaying, !transitioning else { return }
        let remaining = deck.duration - position
        if !preloadTriggered && remaining <= preloadLeadTime {
            preloadTriggered = true
            prepareNextTrack()
        }
        if !thresholdReached && remaining <= crossfadeStartBefore {
            thresholdReached = true
            beginNextTrackWhenReady()
        }
    }

    private func prepareNextTrack() {
        guard let engine = audioEngine, let track = nextTrack() else { return }
        let standby = currentDeckIsA ? engine.deckB : engine.deckA
        if loadedNextURL == track.url.standardizedFileURL, standby.loadedFileURL?.standardizedFileURL == loadedNextURL {
            return
        }
        loadedNextURL = nil
        load(track, on: standby) { [weak self] in
            guard let self else { return }
            self.loadedNextURL = track.url.standardizedFileURL
            if self.thresholdReached { self.beginNextTrackWhenReady() }
        }
    }

    private func beginNextTrackWhenReady() {
        guard isActive, !transitioning, let engine = audioEngine, let track = nextTrack() else {
            if activeEnded && !transitioning { deactivate() }
            return
        }
        let standby = currentDeckIsA ? engine.deckB : engine.deckA
        guard loadedNextURL == track.url.standardizedFileURL,
              standby.loadedFileURL?.standardizedFileURL == loadedNextURL else {
            if !preloadTriggered {
                preloadTriggered = true
                prepareNextTrack()
            }
            return
        }
        if !standby.isPlaying { standby.play() }
        guard standby.isPlaying else {
            fail("Could not start \(track.url.lastPathComponent).")
            return
        }
        transitioning = true
        markPlayed(track)
        incomingCompletionCancellable = standby.$playbackCompletionCount
            .dropFirst()
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in
                guard let self, self.transitioning else { return }
                self.audioEngine?.crossfader = self.currentDeckIsA ? 1 : -1
                self.completeTransition()
                self.currentTrackEnded()
            }
        let target: Float = currentDeckIsA ? 1 : -1
        if activeEnded || abs(engine.crossfader - target) < 0.001 {
            engine.crossfader = target
            completeTransition()
        } else {
            animateCrossfader(to: target)
        }
    }

    private func currentTrackEnded() {
        guard isActive else { return }
        activeEnded = true
        if transitioning {
            if let engine = audioEngine { engine.crossfader = currentDeckIsA ? 1 : -1 }
            completeTransition()
        } else {
            thresholdReached = true
            if !preloadTriggered {
                preloadTriggered = true
                prepareNextTrack()
            }
            beginNextTrackWhenReady()
        }
    }

    private func animateCrossfader(to target: Float) {
        guard let engine = audioEngine else { return }
        let start = engine.crossfader
        let startTime = ProcessInfo.processInfo.systemUptime
        let duration = crossfadeDuration
        crossfadeTimerCancellable = Timer.publish(every: 1.0 / 30, on: .main, in: .common)
            .autoconnect()
            .sink { [weak self] _ in
                guard let self, let engine = self.audioEngine, self.isActive else { return }
                let progress = min(1, Float((ProcessInfo.processInfo.systemUptime - startTime) / duration))
                engine.crossfader = start + (target - start) * progress
                if progress >= 1 { self.completeTransition() }
            }
    }

    private func completeTransition() {
        guard isActive, transitioning, let engine = audioEngine else { return }
        crossfadeTimerCancellable?.cancel()
        crossfadeTimerCancellable = nil
        incomingCompletionCancellable?.cancel()
        incomingCompletionCancellable = nil
        let finished = currentDeckIsA ? engine.deckA : engine.deckB
        finished.pause()
        finished.rewindToBeginning()
        currentDeckIsA.toggle()
        resetTransition()
        startMonitoring()
    }

    private func resetTransition() {
        preloadTriggered = false
        thresholdReached = false
        activeEnded = false
        transitioning = false
        loadedNextURL = nil
    }

    private func load(_ track: Track, on deck: DeckController, completion: @escaping () -> Void) {
        loadCancellable?.cancel()
        let generation = UUID()
        loadGeneration = generation
        deck.load(url: track.url, knownBPM: track.knownBPM)
        loadCancellable = deck.$isLoading
            .filter { !$0 }
            .first()
            .receive(on: DispatchQueue.main)
            .sink { [weak self, weak deck] _ in
                guard let self, self.isActive, self.loadGeneration == generation, let deck else { return }
                guard deck.loadedFileURL?.standardizedFileURL == track.url.standardizedFileURL else {
                    self.fail("Could not load \(track.url.lastPathComponent).")
                    return
                }
                completion()
            }
    }

    private func fail(_ message: String) {
        deactivate()
        errorMessage = message
    }
}
