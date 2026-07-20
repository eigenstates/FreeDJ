import AVFoundation
import Combine
import SwiftUI

/// Holds the downsampled peak data and beat marker positions for one deck's waveform.
final class WaveformData: ObservableObject {

    @Published var peaks: [Float]        = []
    @Published var beatFractions: [Double] = []
    @Published var positionFraction: Double = 0.0

    private weak var deck: DeckController?
    private var timer: AnyCancellable?
    private var cancellables = Set<AnyCancellable>()

    init(deck: DeckController) {
        self.deck = deck

        // Rebuild waveform whenever a new file is loaded (fileName changes)
        deck.$fileName
            .dropFirst()
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in self?.rebuild() }
            .store(in: &cancellables)

        // Update beat markers when BPM is detected
        deck.$detectedBPM
            .dropFirst()
            .receive(on: DispatchQueue.main)
            .sink { [weak self, weak deck] _ in 
                guard let deck, let self else { return }
                guard let buffer = deck.audioBuffer else { return }
                // Recompute just the beat fractions with the new BPM
                let newBeats = BPMAnalyzer.beatTimestamps(buffer: buffer, bpm: deck.detectedBPM ?? 0)
                self.beatFractions = newBeats
            }
            .store(in: &cancellables)

        // 30 fps playhead update
        timer = Timer.publish(every: 1.0 / 30.0, on: .main, in: .common)
            .autoconnect()
            .sink { [weak self] _ in self?.updatePosition() }
    }

    // MARK: - Build peak + beat data from buffer
    private func rebuild() {
        guard let deck else { return }
        DispatchQueue.global(qos: .userInitiated).async { [weak self, weak deck] in
            guard let deck else { return }
            let (newPeaks, newBeats) = Self.compute(deck: deck)
            DispatchQueue.main.async {
                self?.peaks = newPeaks
                self?.beatFractions = newBeats
            }
        }
    }

    private static func compute(deck: DeckController) -> ([Float], [Double]) {
        // Access audioBuffer via the deck's internal state
        // We rebuild from the EQ node's input which reflects live state.
        // For waveform we need raw sample data — DeckController exposes it via a public accessor.
        guard let buffer = deck.audioBuffer else { return ([], []) }
        let targetPoints = 2000
        let peaks = downsample(buffer: buffer, to: targetPoints)
        var beats: [Double] = []
        if let bpm = deck.detectedBPM {
            beats = BPMAnalyzer.beatTimestamps(buffer: buffer, bpm: bpm)
        }
        return (peaks, beats)
    }

    private static func downsample(buffer: AVAudioPCMBuffer, to count: Int) -> [Float] {
        guard let channelData = buffer.floatChannelData else { return [] }
        let frames = Int(buffer.frameLength)
        guard frames > 0, count > 0 else { return [] }
        let hop = max(1, frames / count)
        var result = [Float](repeating: 0, count: count)
        for i in 0..<count {
            let start = i * hop
            let end   = min(start + hop, frames)
            var peak: Float = 0
            for ch in 0..<Int(buffer.format.channelCount) {
                for f in start..<end {
                    peak = max(peak, abs(channelData[ch][f]))
                }
            }
            result[i] = peak
        }
        return result
    }

    // MARK: - Playhead update
    private func updatePosition() {
        guard let deck, deck.duration > 0 else { return }
        deck.updateCurrentPosition()
        positionFraction = deck.duration > 0 ? (deck.currentPosition / deck.duration) : 0
    }
}
