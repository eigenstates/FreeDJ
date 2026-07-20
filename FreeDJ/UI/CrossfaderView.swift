import SwiftUI

/// Horizontal crossfader: A ◄─────●─────► B
struct CrossfaderView: View {
    @Binding var value: Float   // −1 (A) … 0 (equal) … +1 (B)

    @State private var dragStartX: CGFloat = 0
    @State private var dragStartValue: Float = 0

    var body: some View {
        VStack(spacing: 4) {
            Text("CHANNEL MIX")
                .font(.system(size: 9, weight: .semibold))
                .foregroundStyle(.gray)

            GeometryReader { geo in
                let thumbX = CGFloat((Double(value) + 1) / 2) * geo.size.width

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
                        .offset(x: thumbX - 10)
                }
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { drag in
                            if drag.startLocation == drag.location {
                                dragStartX = drag.location.x
                                dragStartValue = value
                            }
                            let delta = Float((drag.location.x - dragStartX) / geo.size.width) * 2
                            value = min(1, max(-1, dragStartValue + delta))
                        }
                )
                .onTapGesture { value = 0 }  // double-tap resets (tap center)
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
