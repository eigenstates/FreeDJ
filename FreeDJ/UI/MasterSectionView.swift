import SwiftUI
import Combine

/// Animated VU meters for both decks and the horizontal crossfader.
struct MasterSectionView: View {
    @ObservedObject var audioEngine: AudioEngine
    @ObservedObject var deckA: DeckController
    @ObservedObject var deckB: DeckController
    @ObservedObject var autoplay: PlaylistAutoplayController
    @ObservedObject private var lowPowerMode = LowPowerMode.shared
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
                    onAutoplayTap?()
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
                                    ? "Show the playing playlist"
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
                    compact: compact,
                    simplified: lowPowerMode.isActive
                )
                VUMeterView(
                    level: deckB.outputLevel,
                    label: "B",
                    color: Color(red: 1.0, green: 0.5, blue: 0.0),
                    compact: compact,
                    simplified: lowPowerMode.isActive
                )
                Spacer()
            }
            .frame(height: compact ? 66 : 110)
        }
        .padding(compact ? 8 : 12)
        .alert("Playlist playback stopped", isPresented: Binding(
            get: { autoplay.errorMessage != nil },
            set: { if !$0 { autoplay.errorMessage = nil } }
        )) {
            Button("OK") { autoplay.errorMessage = nil }
        } message: {
            Text(autoplay.errorMessage ?? "")
        }
    }
}

private struct VUMeterView: View {
    var level: Float
    var label: String
    var color: Color
    var compact: Bool = false
    var simplified: Bool = false

    private var meterWidth: CGFloat { compact ? 12 : 16 }
    private var meterHeight: CGFloat { compact ? 49 : 94 }
    private var labelSize: CGFloat { compact ? 8 : 9 }
    private var fillPosition: CGFloat { CGFloat(AudioPeakMeter.displayPosition(forLevel: level)) }

    var body: some View {
        VStack(alignment: .center, spacing: 4) {
            GeometryReader { geometry in
                ZStack(alignment: .bottom) {
                    Rectangle().fill(Color.gray.opacity(0.15))
                    if simplified {
                        Rectangle()
                            .fill(level >= AudioPeakMeter.clippingLevel ? Color.red :
                                  level >= AudioPeakMeter.cautionLevel ? Color.yellow : Color.green)
                            .frame(height: geometry.size.height * fillPosition)
                    } else {
                        VStack(spacing: 0) {
                            Color.red.frame(height: geometry.size.height * CGFloat(1 - AudioPeakMeter.clippingLevel))
                            Color.yellow.frame(height: geometry.size.height * CGFloat(AudioPeakMeter.clippingLevel - AudioPeakMeter.cautionLevel))
                            Color.green
                        }
                        .mask(alignment: .bottom) {
                            Rectangle()
                                .frame(height: geometry.size.height * fillPosition)
                        }
                    }
                    if level >= AudioPeakMeter.clippingLevel {
                        Rectangle()
                            .fill(Color.red)
                            .frame(height: 2)
                            .offset(y: -geometry.size.height * CGFloat(AudioPeakMeter.clippingLevel))
                    }
                }
            }
            .frame(width: meterWidth, height: meterHeight)
            
            Text(label)
                .font(.system(size: labelSize, weight: .bold))
                .foregroundStyle(.gray)
                .frame(width: meterWidth, alignment: .center)
        }
    }
}
