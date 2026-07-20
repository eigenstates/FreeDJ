import SwiftUI

/// Custom vertical fader (0‑1 range, bottom = 0, top = 1).
struct VerticalSliderView: View {
    @Binding var value: Float
    var label: String = ""
    var color: Color = .white

    @State private var dragStartY: CGFloat = 0
    @State private var dragStartValue: Float = 0

    var body: some View {
        VStack(spacing: 4) {
            if !label.isEmpty {
                Text(label)
                    .font(.system(size: 9, weight: .medium))
                    .foregroundStyle(.gray)
            }
            GeometryReader { geo in
                ZStack(alignment: .bottom) {
                    // Track
                    RoundedRectangle(cornerRadius: 3)
                        .fill(Color.gray.opacity(0.3))
                        .frame(width: 6)
                        .frame(maxWidth: .infinity)

                    // Fill
                    RoundedRectangle(cornerRadius: 3)
                        .fill(color.opacity(0.7))
                        .frame(width: 6, height: geo.size.height * CGFloat(value))
                        .frame(maxWidth: .infinity)

                    // Thumb
                    RoundedRectangle(cornerRadius: 4)
                        .fill(Color.white)
                        .frame(width: 22, height: 10)
                        .offset(y: -geo.size.height * CGFloat(value) + 5)
                        .frame(maxWidth: .infinity)
                }
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { drag in
                            if drag.startLocation == drag.location {
                                dragStartY = drag.location.y
                                dragStartValue = value
                            }
                            let delta = Float((dragStartY - drag.location.y) / geo.size.height)
                            value = min(1.0, max(0.0, dragStartValue + delta))
                        }
                )
            }
        }
    }
}
