import AVFoundation
import Combine
import SwiftUI

/// Holds the downsampled peak data and beat marker positions for one deck's waveform.
final class WaveformData: ObservableObject {

    @Published var peaks: [Float]        = []
    @Published var beatFractions: [Double] = []
    @Published var positionFraction: Double = 0.0
    @Published var isProcessingWaveform: Bool = false

    private weak var deck: DeckController?
    private var timer: AnyCancellable?
    private var cancellables = Set<AnyCancellable>()

    init(deck: DeckController) {
        self.deck = deck

        // Clear waveform when loading starts
        deck.$isLoading
            .receive(on: DispatchQueue.main)
            .sink { [weak self] isLoading in
                if isLoading {
                    self?.peaks = []
                    self?.beatFractions = []
                    self?.isProcessingWaveform = false
                }
            }
            .store(in: &cancellables)

        // Rebuild waveform when the audio buffer is populated (non-nil = load complete)
        deck.$audioBuffer
            .dropFirst()
            .compactMap { $0 }   // only non-nil buffers
            .receive(on: DispatchQueue.main)
            .sink { [weak self] buffer in self?.rebuild(with: buffer) }
            .store(in: &cancellables)

        // Beat markers commented out — not computed during this pass
        // deck.$detectedBPM
        //     .dropFirst()
        //     .receive(on: DispatchQueue.main)
        //     .sink { [weak self, weak deck] _ in
        //         guard let deck, let self else { return }
        //         guard let buffer = deck.audioBuffer else { return }
        //         let newBeats = BPMAnalyzer.beatTimestamps(buffer: buffer, bpm: deck.detectedBPM ?? 0)
        //         self.beatFractions = newBeats
        //     }
        //     .store(in: &cancellables)

        // 30 fps playhead update
        timer = Timer.publish(every: 1.0 / 30.0, on: .main, in: .common)
            .autoconnect()
            .sink { [weak self] _ in self?.updatePosition() }
    }

    // MARK: - Build peak data from buffer
    private func rebuild(with buffer: AVAudioPCMBuffer) {
        isProcessingWaveform = true
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let peaks = Self.downsample(buffer: buffer, to: 2000)
            DispatchQueue.main.async {
                self?.peaks = peaks
                self?.beatFractions = []
                self?.isProcessingWaveform = false
            }
        }
    }

    private func rebuild() {
        guard let deck, let buffer = deck.audioBuffer else { return }
        rebuild(with: buffer)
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
