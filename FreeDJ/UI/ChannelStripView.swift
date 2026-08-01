import SwiftUI

/// One channel strip: BPM, beat-match, volume fader + EQ/pan knobs, play/pause + cue.
struct ChannelStripView: View {
    @ObservedObject var deck: DeckController
    var accentColor: Color
    var mirrored: Bool = false    // true for Deck B to flip knob/fader order
    var compact: Bool = false

    @State private var showFileBrowser = false

    private var stackSpacing: CGFloat { compact ? 7 : 10 }
    private var headerFont: CGFloat { compact ? 9 : 11 }
    private var toggleFont: CGFloat { compact ? 8 : 10 }
    private var horizontalPadding: CGFloat { compact ? 6 : 8 }
    private var controlSpacing: CGFloat { compact ? 6 : 12 }
    private var faderWidth: CGFloat { compact ? 24 : 30 }
    private var faderHeight: CGFloat { compact ? 82 : 140 }
    private var knobScale: CGFloat { compact ? 0.72 : 1.0 }
    private var transportSpacing: CGFloat { compact ? 6 : 12 }
    private var transportButtonWidth: CGFloat { compact ? 32 : 44 }
    private var transportButtonHeight: CGFloat { compact ? 26 : 36 }
    private var transportIconSize: CGFloat { compact ? 12 : 16 }
    private var playIconSize: CGFloat { compact ? 13 : 18 }
    private var cueFontSize: CGFloat { compact ? 9 : 12 }
    private var outerPadding: CGFloat { compact ? 8 : 12 }
    private var cornerRadius: CGFloat { compact ? 10 : 12 }

    var body: some View {
        VStack(spacing: stackSpacing) {

            // BPM + Beat Match
            HStack(spacing: compact ? 6 : 8) {
                Text(bpmLabel)
                    .font(.system(size: headerFont, weight: .semibold, design: .monospaced))
                    .foregroundStyle(deck.detectedBPM != nil ? accentColor : .gray)

                Spacer()

                if compact {
                    Button(action: { deck.isBeatMatchEnabled.toggle() }) {
                        Text("BM")
                            .font(.system(size: toggleFont, weight: .bold))
                            .foregroundStyle(deck.isBeatMatchEnabled ? .black : .white)
                            .frame(width: 30, height: 20)
                            .background(deck.isBeatMatchEnabled ? Color.green : Color.white.opacity(0.12))
                            .clipShape(RoundedRectangle(cornerRadius: 5))
                    }
                    .buttonStyle(.plain)
                    .disabled(deck.detectedBPM == nil)
                } else {
                    Toggle(isOn: $deck.isBeatMatchEnabled) {
                        Text("BeatMatch")
                            .font(.system(size: toggleFont, weight: .medium))
                    }
                    .toggleStyle(SwitchToggleStyle(tint: .green))
                    .disabled(deck.detectedBPM == nil)
                }
            }
            .padding(.horizontal, horizontalPadding)

            // Volume fader + EQ/Pan knobs
            HStack(alignment: .center, spacing: controlSpacing) {
                let fader = VerticalSliderView(value: $deck.volume, label: "VOL", color: accentColor)
                    .frame(width: faderWidth, height: faderHeight)

                let knobs = Group {
                    if compact {
                        VStack(spacing: 4) {
                            HStack(spacing: 6) {
                                knob(value: $deck.eqHigh, label: "HIGH", range: -12...12, resetValue: 0, color: accentColor)
                                knob(value: $deck.eqMid,  label: "MID",  range: -12...12, resetValue: 0, color: accentColor)
                            }
                            HStack(spacing: 6) {
                                knob(value: $deck.eqLow,  label: "LOW",  range: -12...12, resetValue: 0, color: accentColor)
                                knob(value: $deck.pan,    label: "PAN",  range: -1...1,   resetValue: 0, color: .white)
                            }
                        }
                    } else {
                        VStack(spacing: 6) {
                            knob(value: $deck.eqHigh, label: "HIGH", range: -12...12, resetValue: 0, color: accentColor)
                            knob(value: $deck.eqMid,  label: "MID",  range: -12...12, resetValue: 0, color: accentColor)
                            knob(value: $deck.eqLow,  label: "LOW",  range: -12...12, resetValue: 0, color: accentColor)
                            knob(value: $deck.pan,    label: "PAN",  range: -1...1,   resetValue: 0, color: .white)
                        }
                    }
                }
                .scaleEffect(knobScale)

                if mirrored {
                    knobs
                    fader
                } else {
                    fader
                    knobs
                }
            }

            // Transport row
            HStack(spacing: transportSpacing) {
                // Rewind to beginning
                Button(action: { 
                    deck.rewindToBeginning() 
                }) {
                    Image(systemName: "backward.end.fill")
                        .font(.system(size: transportIconSize))
                        .foregroundStyle(accentColor)
                        .frame(width: transportButtonWidth, height: transportButtonHeight)
                        .background(Color.white.opacity(0.08))
                        .clipShape(RoundedRectangle(cornerRadius: 8))
                }
                .buttonStyle(.plain)

                // Play / Pause
                Button(action: { 
                    deck.togglePlayPause() 
                }) {
                    Image(systemName: deck.isPlaying ? "pause.fill" : "play.fill")
                        .font(.system(size: playIconSize))
                        .foregroundStyle(accentColor)
                        .frame(width: transportButtonWidth, height: transportButtonHeight)
                        .background(Color.white.opacity(0.08))
                        .clipShape(RoundedRectangle(cornerRadius: 8))
                }
                .buttonStyle(.plain)

                // Cue
                Button(action: { deck.isCueActive.toggle() }) {
                    Text("CUE")
                        .font(.system(size: cueFontSize, weight: .bold))
                        .foregroundStyle(deck.isCueActive ? .black : .white)
                        .frame(width: transportButtonWidth, height: transportButtonHeight)
                        .background(deck.isCueActive ? Color.green : Color.white.opacity(0.08))
                        .clipShape(RoundedRectangle(cornerRadius: 8))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(outerPadding)
        .background(Color(white: 0.1))
        .clipShape(RoundedRectangle(cornerRadius: cornerRadius))
    }

    private var bpmLabel: String {
        if let bpm = deck.detectedBPM {
            return String(format: "%.0f BPM", bpm)
        }
        return "— BPM"
    }

    @ViewBuilder
    private func knob(value: Binding<Float>, label: String,
                      range: ClosedRange<Float>, resetValue: Float,
                      color: Color) -> some View {
        RotaryKnobView(value: value, label: label, range: range, resetValue: resetValue, color: color)
    }
}

