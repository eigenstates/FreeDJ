import Foundation
import Combine

/// Controls automatic playlist playback with crossfading between Deck A and B.
///
/// Deck assignment: always starts on Deck A, alternates A → B → A.
///
/// Crossfader handoff at threshold:
///   - Crossfader at current-deck side (±0.1): auto-animate to next-deck side.
///   - Crossfader already at next-deck side (±0.1): user pre-crossfaded; finalize immediately.
///   - Crossfader in between: user is in manual control; wait for natural track end.
final class PlaylistAutoplayController: ObservableObject {
    @Published var isActive: Bool = false
    @Published var currentIndex: Int = 0
    @Published var playlist: Playlist? = nil

    private weak var audioEngine: AudioEngine?
    private var cancellables = Set<AnyCancellable>()
    private var crossfadeTimerCancellable: AnyCancellable?
    private var crossfadeTriggered = false
    private var preloadTriggered = false      // set at 30s-before to start loading next track early
    private var currentDeckIsA = true

    private let preloadLeadTime: Double = 30  // seconds before end to begin loading next track

    // MARK: - Settings (live-read from UserDefaults)

    private var crossfadeStartBefore: Double {
        let v = UserDefaults.standard.double(forKey: "FreeDJ.crossfadeStartBefore")
        return v > 0 ? v : 10.0
    }
    private var crossfadeDuration: Double {
        let v = UserDefaults.standard.double(forKey: "FreeDJ.crossfadeDuration")
        return v > 0 ? v : 5.0
    }

    // MARK: - Init

    init(audioEngine: AudioEngine) {
        self.audioEngine = audioEngine
    }

    // MARK: - Activation

    func activate(playlist: Playlist) {
        guard !playlist.tracks.isEmpty, let engine = audioEngine else { return }
        deactivate()

        self.playlist = playlist
        crossfadeTriggered = false
        preloadTriggered = false
        isActive = true

        let deckAPlaying = engine.deckA.isPlaying
        let deckBPlaying = engine.deckB.isPlaying

        if deckAPlaying || deckBPlaying {
            // A track is already in progress — adopt it as the preamble.
            // currentIndex = -1 means "user's track, before the playlist starts".
            // The crossfader and transport are left exactly as-is.
            currentDeckIsA = deckAPlaying   // if both playing, Deck A takes priority
            currentIndex = -1
            startMonitoring()
        } else {
            // Nothing playing — start playlist from the beginning on Deck A.
            currentDeckIsA = true
            currentIndex = 0
            engine.crossfader = -1.0

            let url = URL(fileURLWithPath: playlist.tracks[0])
            engine.deckA.load(url: url, knownBPM: nil)
            engine.deckA.$isLoading
                .filter { !$0 }
                .first()
                .receive(on: DispatchQueue.main)
                .sink { [weak self] _ in
                    guard self?.isActive == true else { return }
                    self?.audioEngine?.deckA.play()
                    self?.startMonitoring()
                }
                .store(in: &cancellables)
        }
    }

    func deactivate() {
        isActive = false
        crossfadeTimerCancellable?.cancel()
        crossfadeTimerCancellable = nil
        cancellables.removeAll()
        crossfadeTriggered = false
        preloadTriggered = false
    }

    // MARK: - Monitoring

    private func startMonitoring() {
        guard let engine = audioEngine else { return }
        let activeDeck = currentDeckIsA ? engine.deckA : engine.deckB

        activeDeck.$currentPosition
            .receive(on: DispatchQueue.main)
            .sink { [weak self] position in
                self?.checkThreshold(position: position, deck: activeDeck)
            }
            .store(in: &cancellables)
    }

    private func checkThreshold(position: Double, deck: DeckController) {
        guard isActive, deck.duration > 0 else { return }
        let remaining = deck.duration - position

        // Stage 1: 30s before end — silently pre-load next track if user is hands-off
        if !preloadTriggered, remaining <= preloadLeadTime {
            preloadTriggered = true
            preloadNextTrack()
        }

        // Stage 2: crossfade threshold — begin the actual crossfade
        if !crossfadeTriggered, remaining <= crossfadeStartBefore {
            crossfadeTriggered = true
            handleThreshold()
        }
    }

    // MARK: - Crossfade logic

    /// Stage 1: silently load the next track on the standby deck 30 s before the end.
    private func preloadNextTrack() {
        guard let engine = audioEngine, let playlist = playlist else { return }
        let nextIndex = currentIndex + 1
        guard nextIndex < playlist.tracks.count else { return }

        let standbyDeck = currentDeckIsA ? engine.deckB : engine.deckA
        let nextURL = URL(fileURLWithPath: playlist.tracks[nextIndex])
        standbyDeck.load(url: nextURL, knownBPM: nil)
    }

    /// Stage 2: at crossfade threshold, wait for the standby deck to finish loading then crossfade.
    private func handleThreshold() {
        guard let engine = audioEngine, let playlist = playlist else { return }
        let nextIndex = currentIndex + 1

        guard nextIndex < playlist.tracks.count else {
            // End of playlist — let current track finish naturally
            let activeDeck = currentDeckIsA ? engine.deckA : engine.deckB
            activeDeck.$currentPosition
                .filter { [weak activeDeck] pos in
                    guard let d = activeDeck, d.duration > 0 else { return false }
                    return pos >= d.duration - 0.3
                }
                .first()
                .receive(on: DispatchQueue.main)
                .sink { [weak self] _ in self?.deactivate() }
                .store(in: &cancellables)
            return
        }

        let standbyDeck = currentDeckIsA ? engine.deckB : engine.deckA

        // If preload hasn't started yet (crossfadeStartBefore > 30s or very short track), load now
        if !preloadTriggered {
            preloadTriggered = true
            let nextURL = URL(fileURLWithPath: playlist.tracks[nextIndex])
            standbyDeck.load(url: nextURL, knownBPM: nil)
        }

        standbyDeck.$isLoading
            .filter { !$0 }
            .first()
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in
                self?.decideCrossfade(nextIndex: nextIndex)
            }
            .store(in: &cancellables)
    }

    private func decideCrossfade(nextIndex: Int) {
        guard let engine = audioEngine, isActive else { return }

        let activeSide: Float = currentDeckIsA ? -1.0 : 1.0
        let nextSide: Float   = currentDeckIsA ?  1.0 : -1.0
        let xfader = engine.crossfader
        let tolerance: Float = 0.1
        let standbyDeck = currentDeckIsA ? engine.deckB : engine.deckA

        if abs(xfader - nextSide) <= tolerance {
            // User already crossfaded — finalize without animation
            completeCrossfade(nextIndex: nextIndex)
        } else if abs(xfader - activeSide) <= tolerance {
            // Crossfader untouched — auto-animate
            standbyDeck.play()
            animateCrossfader(to: nextSide, nextIndex: nextIndex)
        } else {
            // User is manually crossfading — wait for natural track end then switch
            let activeDeck = currentDeckIsA ? engine.deckA : engine.deckB
            activeDeck.$currentPosition
                .filter { [weak activeDeck] pos in
                    guard let d = activeDeck, d.duration > 0 else { return false }
                    return pos >= d.duration - 0.3
                }
                .first()
                .receive(on: DispatchQueue.main)
                .sink { [weak self] _ in
                    guard self?.isActive == true else { return }
                    standbyDeck.play()
                    self?.completeCrossfade(nextIndex: nextIndex)
                }
                .store(in: &cancellables)
        }
    }

    private func animateCrossfader(to target: Float, nextIndex: Int) {
        guard let engine = audioEngine else { return }
        let start = engine.crossfader
        let duration = crossfadeDuration
        let fps: Double = 30
        let totalSteps = max(1, Int(duration * fps))
        var step = 0

        crossfadeTimerCancellable = Timer.publish(every: 1.0 / fps, on: .main, in: .common)
            .autoconnect()
            .sink { [weak self] _ in
                guard let self = self, let engine = self.audioEngine else { return }
                step += 1
                let progress = Float(step) / Float(totalSteps)
                if progress >= 1.0 {
                    engine.crossfader = target
                    self.crossfadeTimerCancellable?.cancel()
                    self.crossfadeTimerCancellable = nil
                    self.completeCrossfade(nextIndex: nextIndex)
                } else {
                    engine.crossfader = start + (target - start) * progress
                }
            }
    }

    private func completeCrossfade(nextIndex: Int) {
        guard let engine = audioEngine else { return }
        let finishedDeck = currentDeckIsA ? engine.deckA : engine.deckB
        finishedDeck.pause()
        finishedDeck.rewindToBeginning()

        currentIndex = nextIndex
        currentDeckIsA = !currentDeckIsA
        crossfadeTriggered = false
        preloadTriggered = false

        // Clear old subscriptions, start monitoring the new active deck
        cancellables.removeAll()
        startMonitoring()
    }
}
