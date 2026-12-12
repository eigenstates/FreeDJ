import SwiftUI
import Combine

/// Animated VU meters for both decks and the horizontal crossfader.
struct MasterSectionView: View {
    @ObservedObject var audioEngine: AudioEngine
    @ObservedObject var deckA: DeckController
    @ObservedObject var deckB: DeckController
    @ObservedObject var autoplay: PlaylistAutoplayController
    var compact: Bool = false
    var onAutoplayTap: (() -> Void)? = nil

    init(audioEngine: AudioEngine,
         autoplay: PlaylistAutoplayController,
         compact: Bool = false,
         onAutoplayTap: (() -> Void)? = nil) {
        self.audioEngine = audioEngine
        self.deckA = audioEngine.deckA
        self.deckB = audioEngine.deckB
        self.autoplay = autoplay
        self.compact = compact
        self.onAutoplayTap = onAutoplayTap
    }

    var body: some View {
        VStack(spacing: compact ? 8 : 16) {
            // Master volume + AUTO button
            VStack(spacing: compact ? 2 : 4) {
                VerticalSliderView(value: $audioEngine.masterVolume, color: .white)
                    .frame(width: compact ? 22 : 30, height: compact ? 44 : 60)
                Text("MASTER")
                    .font(.system(size: compact ? 8 : 9, weight: .semibold))
                    .foregroundStyle(.gray)
                Button {
                    if autoplay.isActive { autoplay.deactivate() } else { onAutoplayTap?() }
                } label: {
                    HStack(spacing: compact ? 0 : 3) {
                        Image(systemName: "music.note.list")
                            .font(.system(size: compact ? 13 : 10, weight: .semibold))
                        if !compact {
                            Text("AUTO")
                                .font(.system(size: 8, weight: .semibold, design: .monospaced))
                        }
                    }
                    .fixedSize()
                    .foregroundStyle(autoplay.isActive ? .green : .gray)
                    .padding(.horizontal, compact ? 4 : 5)
                    .padding(.vertical, compact ? 2 : 3)
                    .background(RoundedRectangle(cornerRadius: 3)
                        .fill(autoplay.isActive ? Color.green.opacity(0.15) : Color(white: 0.12)))
                    .overlay(RoundedRectangle(cornerRadius: 3)
                        .stroke(autoplay.isActive ? Color.green.opacity(0.6) : Color(white: 0.25), lineWidth: 1))
                }
                .accessibilityLabel(autoplay.isActive
                                    ? "Stop automatic playlist playback"
                                    : "Choose a playlist for automatic playback")
                .buttonStyle(.plain)
            }
            .frame(maxWidth: .infinity)
            .padding(.bottom, compact ? 10 : 40)

            // VU Meters at bottom
            HStack(alignment: .bottom, spacing: compact ? 14 : 30) {
                Spacer()
                VUMeterView(
                    level: deckA.outputLevel,
                    label: "A",
                    color: Color(red: 0.17, green: 0.5, blue: 1.0),
                    compact: compact
                )
                VUMeterView(
                    level: deckB.outputLevel,
                    label: "B",
                    color: Color(red: 1.0, green: 0.5, blue: 0.0),
                    compact: compact
                )
                Spacer()
            }
            .frame(height: compact ? 66 : 110)
        }
        .padding(compact ? 8 : 12)
    }
}

private struct VUMeterView: View {
    var level: Float
    var label: String
    var color: Color
    var compact: Bool = false

    private var segments: Int { compact ? 10 : 17 }
    private var segmentHeight: CGFloat { compact ? 4 : 6 }
    private var segmentWidth: CGFloat { compact ? 12 : 16 }
    private var segmentSpacing: CGFloat { compact ? 1 : 2 }
    private var labelSize: CGFloat { compact ? 8 : 9 }

    var body: some View {
        VStack(alignment: .center, spacing: 4) {
            // Meter segments
            VStack(spacing: segmentSpacing) {
                ForEach((0..<segments).reversed(), id: \.self) { i in
                    let threshold = Float(i) / Float(segments)
                    let lit = level > threshold
                    RoundedRectangle(cornerRadius: 2)
                        .fill(segmentColor(index: i, lit: lit))
                        .frame(width: segmentWidth, height: segmentHeight)
                }
            }
            
            // Label below
            Text(label)
                .font(.system(size: labelSize, weight: .bold))
                .foregroundStyle(.gray)
                .frame(width: segmentWidth, alignment: .center)
        }
    }

    private func segmentColor(index: Int, lit: Bool) -> Color {
        guard lit else { return Color.gray.opacity(0.15) }
        // Calibrated to match professional DJ software (Serato/Traktor style):
        // Scale is -48…0 dBFS across 17 segments.
        // Red:    segments 15-16  →  -6…0 dBFS   (danger/clip zone)
        // Yellow: segments 10-14  →  -20…-6 dBFS (working level)
        // Green:  segments  0-9   →  -48…-20 dBFS (headroom)
        if index >= 15 { return .red }
        if index >= 10 { return .yellow }
        return .green
    }
}
