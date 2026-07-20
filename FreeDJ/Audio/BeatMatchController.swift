import AVFoundation
import Combine

/// Handles beat-matching between the two decks.
/// Sets AVAudioUnitTimePitch.rate on the source deck to match the target deck's BPM.
final class BeatMatchController: ObservableObject {

    weak var deckA: DeckController?
    weak var deckB: DeckController?

    private var cancellables = Set<AnyCancellable>()

    init(deckA: DeckController, deckB: DeckController) {
        self.deckA = deckA
        self.deckB = deckB
        observeDecks()
    }

    private func observeDecks() {
        deckA?.$isBeatMatchEnabled
            .receive(on: DispatchQueue.main)
            .sink { [weak self] enabled in self?.updateBeatMatch(changedDeck: self?.deckA, enabled: enabled) }
            .store(in: &cancellables)

        deckB?.$isBeatMatchEnabled
            .receive(on: DispatchQueue.main)
            .sink { [weak self] enabled in self?.updateBeatMatch(changedDeck: self?.deckB, enabled: enabled) }
            .store(in: &cancellables)
    }

    func updateBeatMatch(changedDeck: DeckController?, enabled: Bool) {
        guard let deck = changedDeck else { return }
        guard enabled else {
            // Restore normal rate
            rampRate(deck: deck, to: 1.0)
            return
        }

        let otherDeck: DeckController? = (deck.id == .a) ? deckB : deckA
        guard let other = otherDeck else {
            deck.isBeatMatchEnabled = false
            return
        }

        // Other deck must have a track loaded and not finished
        guard other.duration > 0 else {
            deck.isBeatMatchEnabled = false
            return
        }

        // Both decks must have detected BPM
        guard let sourceBPM = deck.detectedBPM,
              let targetBPM = other.detectedBPM else {
            // If other deck has no BPM either, just disable
            deck.isBeatMatchEnabled = false
            return
        }

        let rate = Float(targetBPM / sourceBPM)
        rampRate(deck: deck, to: rate)
    }

    /// Smoothly ramp AVAudioUnitTimePitch.rate to avoid clicks.
    private func rampRate(deck: DeckController, to target: Float) {
        let steps = 20
        let current = deck.timePitchNode.rate
        let delta   = (target - current) / Float(steps)
        var step    = 0

        Timer.scheduledTimer(withTimeInterval: 0.025, repeats: true) { timer in
            step += 1
            deck.timePitchNode.rate = current + delta * Float(step)
            if step >= steps {
                deck.timePitchNode.rate = target
                timer.invalidate()
            }
        }
    }
}
