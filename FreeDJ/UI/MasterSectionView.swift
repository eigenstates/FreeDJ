import SwiftUI
import Combine

/// Animated VU meters for both decks and the horizontal crossfader.
struct MasterSectionView: View {
    @ObservedObject var audioEngine: AudioEngine
    @ObservedObject var deckA: DeckController
    @ObservedObject var deckB: DeckController

    init(audioEngine: AudioEngine) {
        self.audioEngine = audioEngine
        self.deckA = audioEngine.deckA
        self.deckB = audioEngine.deckB
    }

    var body: some View {
        VStack(spacing: 16) {
            // Master volume at top
            HStack(spacing: 6) {
                Spacer()
                VStack(spacing: 4) {
                    VerticalSliderView(value: $audioEngine.masterVolume, color: .white)
                        .frame(width: 30, height: 60)
                    Text("MASTER")
                        .font(.system(size: 9, weight: .semibold))
                        .foregroundStyle(.gray)
                }
                Spacer()
            }
            .padding(.bottom, 40)

            // VU Meters at bottom
            HStack(alignment: .bottom, spacing: 30) {
                Spacer()
                VUMeterView(
                    level: deckA.outputLevel,
                    label: "A",
                    color: Color(red: 0.17, green: 0.5, blue: 1.0)
                )
                VUMeterView(
                    level: deckB.outputLevel,
                    label: "B",
                    color: Color(red: 1.0, green: 0.5, blue: 0.0)
                )
                Spacer()
            }
            .frame(height: 110)
        }
        .padding(12)
    }
}

private struct VUMeterView: View {
    var level: Float
    var label: String
    var color: Color

    private let segments = 17

    var body: some View {
        VStack(alignment: .center, spacing: 4) {
            // Meter segments
            VStack(spacing: 2) {
                ForEach((0..<segments).reversed(), id: \.self) { i in
                    let threshold = Float(i) / Float(segments)
                    let lit = level > threshold
                    RoundedRectangle(cornerRadius: 2)
                        .fill(segmentColor(index: i, lit: lit))
                        .frame(width: 16, height: 6)
                }
            }
            
            // Label below
            Text(label)
                .font(.system(size: 9, weight: .bold))
                .foregroundStyle(.gray)
                .frame(width: 16, alignment: .center)
        }
    }

    private func segmentColor(index: Int, lit: Bool) -> Color {
        guard lit else { return Color.gray.opacity(0.15) }
        // Green zone: 0-50% (segments 0-8)
        // Yellow zone: 50-82% (segments 9-13)
        // Red zone: 82-100% (segments 14-16)
        if index >= 14 { return .red }           // Red (82-100%)
        if index >= 9  { return .yellow }        // Yellow (50-82%)
        return .green                            // Green (0-50%)
    }
}
