import SwiftUI

/// Center-biased vertical tempo fader (±range%, default ±10%).
///
/// - Tick marks are calibrated to the track's BPM when available.
///   Minor ticks at the smallest visible BPM interval (~4 px apart),
///   major ticks every 4 minor ticks, centre tick always shown.
/// - Dragging snaps to 1/8 BPM when BPM is known; to 0.1% otherwise.
/// - Double-tap resets to 0%.
/// - Dragging up = faster (+%), dragging down = slower (−%).
struct TempoSliderView: View {
    @Binding var tempo: Float          // −range…+range (percent)
    var bpm: Double? = nil             // detected BPM for calibrated ticks & snapping
    var range: Float = 10.0           // ±%
    var color: Color = .white

    @GestureState private var dragY: CGFloat? = nil

    var body: some View {
        VStack(spacing: 3) {
            // Numeric readout
            Text(tempoLabel)
                .font(.system(size: 8, weight: .medium, design: .monospaced))
                .foregroundStyle(tempo == 0 ? .gray : (tempo > 0 ? color : .orange))
                .frame(height: 10)

            GeometryReader { geo in
                let h    = geo.size.height
                let halfH = h / 2.0

                // Use dragY position while dragging, binding value otherwise
                let displayTempo: Float = dragY.map { y in
                    rawTempo(fromY: max(0, min(y, h)), halfH: halfH)
                } ?? tempo

                let thumbY = halfH - CGFloat(displayTempo / range) * halfH

                let ticks = computeTicks(halfH: halfH)

                ZStack(alignment: .topLeading) {

                    // ── Canvas: track + ticks + centre-fill ─────────────────
                    Canvas { ctx, size in
                        let trackX: CGFloat = 8   // track centre x
                        let tickStart: CGFloat = trackX + 3

                        // Track background
                        var track = Path()
                        track.move(to:   CGPoint(x: trackX, y: 0))
                        track.addLine(to: CGPoint(x: trackX, y: size.height))
                        ctx.stroke(track, with: .color(.white.opacity(0.18)), lineWidth: 4)

                        // Fill from centre to thumb
                        if abs(displayTempo) > 0.05 {
                            let top    = displayTempo > 0 ? thumbY : halfH
                            let bottom = displayTempo > 0 ? halfH  : thumbY
                            var fill = Path()
                            fill.move(to:   CGPoint(x: trackX, y: top))
                            fill.addLine(to: CGPoint(x: trackX, y: bottom))
                            let fillColor = displayTempo > 0 ? color : Color.orange
                            ctx.stroke(fill, with: .color(fillColor.opacity(0.65)), lineWidth: 4)
                        }

                        // Tick marks (right side of track)
                        for tick in ticks {
                            let y      = halfH - CGFloat(tick.pct / Double(range)) * halfH
                            let len: CGFloat = tick.isCenter ? 15 : (tick.isMajor ? 10 : 6)
                            let alpha: Double = tick.isCenter ? 0.75 : (tick.isMajor ? 0.50 : 0.28)
                            let lw: CGFloat   = tick.isCenter ? 1.5 : 1.0

                            var p = Path()
                            p.move(to:   CGPoint(x: tickStart, y: y))
                            p.addLine(to: CGPoint(x: tickStart + len, y: y))
                            ctx.stroke(p, with: .color(.white.opacity(alpha)), lineWidth: lw)
                        }
                    }

                    // ── Thumb ────────────────────────────────────────────────
                    RoundedRectangle(cornerRadius: 3)
                        .fill(Color.white)
                        .frame(width: 18, height: 7)
                        .offset(x: 0, y: thumbY - 3.5)
                }
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .updating($dragY) { drag, y, _ in
                            y = max(0, min(drag.location.y, h))
                        }
                        .onChanged { drag in
                            let raw = rawTempo(fromY: max(0, min(drag.location.y, h)), halfH: halfH)
                            tempo = snap(raw)
                        }
                        .onEnded { drag in
                            let raw = rawTempo(fromY: max(0, min(drag.location.y, h)), halfH: halfH)
                            tempo = snap(raw)
                        }
                )
                .onTapGesture(count: 2) { tempo = 0 }
            }

            Text("TEMPO")
                .font(.system(size: 7, weight: .medium))
                .foregroundStyle(.gray)
                .frame(height: 9)
        }
    }

    // MARK: - Helpers

    private var tempoLabel: String {
        tempo == 0 ? " 0.0%" : String(format: "%+.1f%%", tempo)
    }

    /// Convert a drag Y position to a tempo % value.
    private func rawTempo(fromY y: CGFloat, halfH: CGFloat) -> Float {
        let raw = Float((halfH - y) / halfH) * range
        return max(-range, min(range, raw))
    }

    /// Snap to nearest 1/8 BPM when BPM is known, else 0.1% steps.
    private func snap(_ raw: Float) -> Float {
        if let bpm, bpm > 0 {
            let step: Double = 0.125   // 1/8 BPM
            let bpmOff = Double(raw) / 100.0 * bpm
            let snapped = (bpmOff / step).rounded() * step
            return max(-range, min(range, Float(snapped / bpm * 100.0)))
        }
        return max(-range, min(range, (raw * 10).rounded() / 10))
    }

    // MARK: - Tick computation

    private struct TickInfo {
        let pct: Double
        let isMajor: Bool
        let isCenter: Bool
    }

    /// Compute tick positions (expressed as % offsets from 0) for the slider height.
    private func computeTicks(halfH: CGFloat) -> [TickInfo] {
        var ticks = [TickInfo(pct: 0, isMajor: true, isCenter: true)]
        let range = Double(self.range)

        if let bpm, bpm > 0 {
            let bpmHalfRange = bpm * range / 100.0      // max BPM change
            let pixPerBPM    = Double(halfH) / bpmHalfRange

            // Choose minor step so ticks are ≥4 px apart
            let steps: [Double] = [0.125, 0.25, 0.5, 1, 2, 4, 8]
            let minorBPM = steps.first { $0 * pixPerBPM >= 4.0 } ?? 8.0
            let majorBPM = minorBPM * 4.0

            var offset = minorBPM
            while offset <= bpmHalfRange + 0.001 {
                let pct     = offset / bpm * 100.0
                let isMajor = (offset / majorBPM).truncatingRemainder(dividingBy: 1) < 0.05
                if pct <= range + 0.001 {
                    ticks.append(TickInfo(pct:  pct, isMajor: isMajor, isCenter: false))
                    ticks.append(TickInfo(pct: -pct, isMajor: isMajor, isCenter: false))
                }
                offset += minorBPM
            }
        } else {
            // No BPM: fixed % ticks every 2%, major every 4%
            for pct in stride(from: 2.0, through: range, by: 2.0) {
                let isMajor = pct.truncatingRemainder(dividingBy: 4.0) < 0.1
                ticks.append(TickInfo(pct:  pct, isMajor: isMajor, isCenter: false))
                ticks.append(TickInfo(pct: -pct, isMajor: isMajor, isCenter: false))
            }
        }
        return ticks
    }
}
