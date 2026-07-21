import SwiftUI

/// One channel strip: BPM, beat-match, volume fader + EQ/pan knobs, play/pause + cue.
struct ChannelStripView: View {
    @ObservedObject var deck: DeckController
    var accentColor: Color
    var mirrored: Bool = false    // true for Deck B to flip knob/fader order

    @State private var showFileBrowser = false

    var body: some View {
        VStack(spacing: 10) {

            // BPM + Beat Match
            HStack(spacing: 8) {
                Text(bpmLabel)
                    .font(.system(size: 11, weight: .semibold, design: .monospaced))
                    .foregroundStyle(deck.detectedBPM != nil ? accentColor : .gray)

                Spacer()

                Toggle(isOn: $deck.isBeatMatchEnabled) {
                    Text("BeatMatch")
                        .font(.system(size: 10, weight: .medium))
                }
                .toggleStyle(SwitchToggleStyle(tint: .green))
                .disabled(deck.detectedBPM == nil)
            }
            .padding(.horizontal, 8)

            // Volume fader + EQ/Pan knobs
            HStack(alignment: .center, spacing: 12) {
                let fader = VerticalSliderView(value: $deck.volume, label: "VOL", color: accentColor)
                    .frame(width: 30, height: 140)

                let knobs = VStack(spacing: 6) {
                    RotaryKnobView(value: $deck.eqHigh, label: "HIGH", range: -12...12, resetValue: 0, color: accentColor)
                    RotaryKnobView(value: $deck.eqMid,  label: "MID",  range: -12...12, resetValue: 0, color: accentColor)
                    RotaryKnobView(value: $deck.eqLow,  label: "LOW",  range: -12...12, resetValue: 0, color: accentColor)
                    RotaryKnobView(value: $deck.pan,    label: "PAN",  range: -1...1,   resetValue: 0, color: .white)
                }

                if mirrored {
                    knobs
                    fader
                } else {
                    fader
                    knobs
                }
            }

            // Transport row
            HStack(spacing: 12) {
                // Rewind to beginning
                Button(action: { 
                    deck.rewindToBeginning() 
                }) {
                    Image(systemName: "backward.end.fill")
                        .font(.system(size: 16))
                        .foregroundStyle(accentColor)
                        .frame(width: 44, height: 36)
                        .background(Color.white.opacity(0.08))
                        .clipShape(RoundedRectangle(cornerRadius: 8))
                }
                .buttonStyle(.plain)

                // Play / Pause
                Button(action: { 
                    deck.togglePlayPause() 
                }) {
                    Image(systemName: deck.isPlaying ? "pause.fill" : "play.fill")
                        .font(.system(size: 18))
                        .foregroundStyle(accentColor)
                        .frame(width: 44, height: 36)
                        .background(Color.white.opacity(0.08))
                        .clipShape(RoundedRectangle(cornerRadius: 8))
                }
                .buttonStyle(.plain)

                // Cue
                Button(action: { deck.isCueActive.toggle() }) {
                    Text("CUE")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(deck.isCueActive ? .black : .white)
                        .frame(width: 44, height: 36)
                        .background(deck.isCueActive ? Color.green : Color.white.opacity(0.08))
                        .clipShape(RoundedRectangle(cornerRadius: 8))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(12)
        .background(Color(white: 0.1))
        .clipShape(RoundedRectangle(cornerRadius: 12))
    }

    private var bpmLabel: String {
        if let bpm = deck.detectedBPM {
            return String(format: "%.0f BPM", bpm)
        }
        return "— BPM"
    }
}

