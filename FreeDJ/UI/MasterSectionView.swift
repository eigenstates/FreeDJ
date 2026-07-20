import SwiftUI
import Combine

/// Animated VU meters for both decks and the horizontal crossfader.
struct MasterSectionView: View {
    @ObservedObject var audioEngine: AudioEngine

    @State private var levelA: Float = 0
    @State private var levelB: Float = 0
    private let timer = Timer.publish(every: 1.0 / 30, on: .main, in: .common).autoconnect()

    var body: some View {
        VStack(spacing: 16) {
            // VU Meters
            HStack(alignment: .bottom, spacing: 20) {
                VUMeterView(level: levelA, label: "A", color: Color(red: 0.17, green: 0.5, blue: 1.0))
                VUMeterView(level: levelB, label: "B", color: Color(red: 1.0, green: 0.5, blue: 0.0))
            }
            .frame(height: 120)
            .onReceive(timer) { _ in
                // Approximate level from volume × 0.8 (visual approximation)
                levelA = audioEngine.deckA.volume * audioEngine.deckA.mixerNode.outputVolume
                levelB = audioEngine.deckB.volume * audioEngine.deckB.mixerNode.outputVolume
            }

            // Master volume
            HStack(spacing: 6) {
                Text("MASTER")
                    .font(.system(size: 9, weight: .semibold))
                    .foregroundStyle(.gray)
                VerticalSliderView(value: $audioEngine.masterVolume, color: .white)
                    .frame(width: 30, height: 60)
            }
        }
        .padding(12)
    }
}

private struct VUMeterView: View {
    var level: Float
    var label: String
    var color: Color

    private let segments = 12

    var body: some View {
        VStack(spacing: 2) {
            ForEach((0..<segments).reversed(), id: \.self) { i in
                let threshold = Float(i) / Float(segments)
                let lit = level > threshold
                RoundedRectangle(cornerRadius: 2)
                    .fill(segmentColor(index: i, lit: lit))
                    .frame(width: 16, height: 6)
            }
            Text(label)
                .font(.system(size: 9, weight: .bold))
                .foregroundStyle(.gray)
        }
    }

    private func segmentColor(index: Int, lit: Bool) -> Color {
        guard lit else { return Color.gray.opacity(0.15) }
        if index >= segments - 2 { return .red }
        if index >= segments - 4 { return .yellow }
        return color
    }
}
