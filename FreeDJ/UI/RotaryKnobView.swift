import SwiftUI

/// Rotary knob with drag-to-rotate and double-tap to reset.
struct RotaryKnobView: View {
    @Binding var value: Float          // expected −1…+1 or 0…1 per context
    var label: String = ""
    var range: ClosedRange<Float> = -1...1
    var resetValue: Float = 0
    var color: Color = .white

    @State private var dragStartY: CGFloat = 0
    @State private var dragStartValue: Float = 0

    private var normalised: Double {
        Double((value - range.lowerBound) / (range.upperBound - range.lowerBound))
    }

    // Rotation: −135° to +135° maps to 0…1
    private var rotationDeg: Double { (normalised - 0.5) * 270 }

    var body: some View {
        VStack(spacing: 3) {
            ZStack {
                // Outer ring
                Circle()
                    .stroke(Color.gray.opacity(0.4), lineWidth: 3)
                    .frame(width: 38, height: 38)

                // Arc fill
                Circle()
                    .trim(from: 0.125, to: 0.125 + 0.75 * normalised)
                    .stroke(color.opacity(0.8), style: StrokeStyle(lineWidth: 3, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .frame(width: 38, height: 38)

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
                        if drag.startLocation == drag.location {
                            dragStartY = drag.location.y
                            dragStartValue = value
                        }
                        let sensitivity: Float = 0.005
                        let delta = Float(dragStartY - drag.location.y) * sensitivity * (range.upperBound - range.lowerBound)
                        value = min(range.upperBound, max(range.lowerBound, dragStartValue + delta))
                    }
            )
            .onTapGesture(count: 2) { value = resetValue }

            if !label.isEmpty {
                Text(label)
                    .font(.system(size: 9, weight: .medium))
                    .foregroundStyle(.gray)
            }
        }
    }
}
