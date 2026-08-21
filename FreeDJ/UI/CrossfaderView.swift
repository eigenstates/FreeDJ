import SwiftUI

/// Horizontal crossfader: A ◄─────●─────► B
struct CrossfaderView: View {
    @Binding var value: Float   // −1 (A) … 0 (equal) … +1 (B)
    @GestureState private var dragX: CGFloat? = nil  // Mouse X position during drag, nil when not dragging

    var body: some View {
        VStack(spacing: 4) {
            Text("CHANNEL MIX")
                .font(.system(size: 9, weight: .semibold))
                .foregroundStyle(.gray)

            GeometryReader { geo in
                // During drag, calculate from mouse position; otherwise use binding value
                let displayValue = dragX.map { x -> Float in
                    let normalized = Float(x / geo.size.width) * 2 - 1
                    return min(1, max(-1, normalized))
                } ?? value
                
                let thumbCenterX = CGFloat((Double(displayValue) + 1) / 2) * geo.size.width

                ZStack(alignment: .leading) {
                    // Track
                    RoundedRectangle(cornerRadius: 3)
                        .fill(Color.gray.opacity(0.3))
                        .frame(height: 6)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 9)

                    // Thumb
                    RoundedRectangle(cornerRadius: 5)
                        .fill(Color.white)
                        .frame(width: 20, height: 24)
                        .offset(x: thumbCenterX - 10)
                }
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .updating($dragX) { drag, x, _ in
                            // Clamp X to track bounds
                            x = max(0, min(drag.location.x, geo.size.width))
                        }
                        .onChanged { drag in
                            let clampedX = max(0, min(drag.location.x, geo.size.width))
                            let normalized = Float(clampedX / geo.size.width) * 2 - 1
                            value = min(1, max(-1, normalized))
                        }
                        .onEnded { drag in
                            let clampedX = max(0, min(drag.location.x, geo.size.width))
                            let normalized = Float(clampedX / geo.size.width) * 2 - 1
                            value = min(1, max(-1, normalized))
                        }
                )
                .onTapGesture { value = 0 }
            }
            .frame(height: 24)

            HStack {
                Text("A").font(.system(size: 10, weight: .bold)).foregroundStyle(Color(red: 0.17, green: 0.5, blue: 1.0))
                Spacer()
                Text("B").font(.system(size: 10, weight: .bold)).foregroundStyle(Color(red: 1.0, green: 0.5, blue: 0.0))
            }
        }
        .padding(.horizontal, 16)
    }
}
