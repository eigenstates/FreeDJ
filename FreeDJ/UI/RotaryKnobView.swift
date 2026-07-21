import SwiftUI
import Combine

/// Rotary knob with drag-to-rotate and double-tap to reset.
struct RotaryKnobView: View {
    @Binding var value: Float          // expected −1…+1 or 0…1 per context
    var label: String = ""
    var range: ClosedRange<Float> = -1...1
    var resetValue: Float = 0
    var color: Color = .white

    @State private var dragStartY: CGFloat = 0
    @State private var dragStartValue: Float = 0
    @State private var lastTapTime: Date?
    @State private var tapResetTimer: AnyCancellable?

    private var normalised: Double {
        Double((value - range.lowerBound) / (range.upperBound - range.lowerBound))
    }

    private var resetNormalised: Double {
        Double((resetValue - range.lowerBound) / (range.upperBound - range.lowerBound))
    }

    // Rotation: −135° to +135° maps to 0…1
    private var rotationDeg: Double { (normalised - 0.5) * 270 }

    // Arc trim values for bidirectional fill from center (top)
    private var arcTrim: (from: Double, to: Double) {
        // Trim position at top is at 0
        let centerTrimPos = 0.0
        // Map the normalized change to trim arc width (270° = 0.75 of circle)
        let arcOffset = (normalised - resetNormalised) * 0.75
        
        if arcOffset >= 0 {
            // Fill right: from center to current
            return (centerTrimPos, centerTrimPos + arcOffset)
        } else {
            // Fill left: wrap around (from current wrapped, to 1.0 which is same as 0)
            return (1.0 + arcOffset, 1.0)
        }
    }

    var body: some View {
        VStack(spacing: 3) {
            ZStack {
                // Outer ring
                Circle()
                    .stroke(Color.gray.opacity(0.4), lineWidth: 3)
                    .frame(width: 38, height: 38)

                // Arc fill (only when value changed from reset)
                if value != resetValue {
                    Circle()
                        .trim(from: arcTrim.from, to: arcTrim.to)
                        .stroke(color.opacity(0.8), style: StrokeStyle(lineWidth: 3, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                        .frame(width: 38, height: 38)
                }

                // Knob body
                Circle()
                    .fill(Color(white: 0.25))
                    .frame(width: 30, height: 30)

                // Indicator dot
                Circle()
                    .fill(Color.white)
                    .frame(width: 4, height: 4)
                    .offset(y: -10)
                    .rotationEffect(.degrees(rotationDeg))
            }
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { drag in
                        // Cancel any pending double-tap on movement
                        if drag.startLocation.distance(to: drag.location) > 1 {
                            tapResetTimer?.cancel()
                            tapResetTimer = nil
                        }
                        
                        if drag.startLocation == drag.location {
                            dragStartY = drag.location.y
                            dragStartValue = value
                        }
                        let sensitivity: Float = 0.005
                        let delta = Float(dragStartY - drag.location.y) * sensitivity * (range.upperBound - range.lowerBound)
                        value = min(range.upperBound, max(range.lowerBound, dragStartValue + delta))
                    }
                    .onEnded { drag in
                        // Check if this was a tap (minimal movement)
                        if drag.startLocation.distance(to: drag.location) < 1 {
                            if let last = lastTapTime, Date().timeIntervalSince(last) < 0.3 {
                                // Double-tap detected
                                value = resetValue
                                lastTapTime = nil
                                tapResetTimer?.cancel()
                            } else {
                                // First tap
                                lastTapTime = Date()
                                tapResetTimer = Timer.publish(every: 0.35, on: .main, in: .common)
                                    .autoconnect()
                                    .prefix(1)
                                    .sink { _ in
                                        lastTapTime = nil
                                    }
                            }
                        }
                    }
            )

            if !label.isEmpty {
                Text(label)
                    .font(.system(size: 9, weight: .medium))
                    .foregroundStyle(.gray)
            }
        }
    }
}

extension CGPoint {
    func distance(to other: CGPoint) -> CGFloat {
        let dx = other.x - x
        let dy = other.y - y
        return sqrt(dx * dx + dy * dy)
    }
}

