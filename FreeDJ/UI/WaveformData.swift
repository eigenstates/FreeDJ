import AVFoundation
import Combine
import SwiftUI

/// Holds the downsampled peak data and beat marker positions for one deck's waveform.
final class WaveformData: ObservableObject {

    @Published var peaks: [Float]          = []
    @Published var beatFractions: [Double] = []
    @Published var positionFraction: Double = 0.0
    @Published var isProcessingWaveform: Bool = false

    private weak var deck: DeckController?
    private var timer: AnyCancellable?
    private var cancellables = Set<AnyCancellable>()

    init(deck: DeckController) {
        self.deck = deck

        // Clear waveform when a new load starts
        deck.$isLoading
            .receive(on: DispatchQueue.main)
            .sink { [weak self] isLoading in
                if isLoading {
                    self?.peaks = []
                    self?.beatFractions = []
                    self?.isProcessingWaveform = true
                }
            }
            .store(in: &cancellables)

        // Receive pre-computed peaks from DeckController (no buffer kept in RAM)
        deck.$waveformPeaks
            .dropFirst()
            .filter { !$0.isEmpty }
            .receive(on: DispatchQueue.main)
            .sink { [weak self] peaks in
                self?.peaks = peaks
                self?.beatFractions = []
                self?.isProcessingWaveform = false
            }
            .store(in: &cancellables)

        // 30 fps playhead update
        timer = Timer.publish(every: 1.0 / 30.0, on: .main, in: .common)
            .autoconnect()
            .sink { [weak self] _ in self?.updatePosition() }
    }

    // MARK: - Playhead update
    private func updatePosition() {
        guard let deck, deck.duration > 0 else { return }
        deck.updateCurrentPosition()
        positionFraction = deck.currentPosition / deck.duration
    }
}
