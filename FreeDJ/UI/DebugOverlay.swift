import SwiftUI

/// Debug overlay that shows grid lines and component labels
struct DebugOverlay: View {
    @State private var showDebug = false
    
    var body: some View {
        ZStack {
            if showDebug {
                Canvas { context, size in
                    // Draw vertical grid lines every 50px
                    for x in stride(from: 0, through: size.width, by: 50) {
                        var path = Path()
                        path.move(to: CGPoint(x: x, y: 0))
                        path.addLine(to: CGPoint(x: x, y: size.height))
                        context.stroke(path, with: .color(.cyan.opacity(0.2)), lineWidth: 1)
                    }
                    
                    // Draw horizontal grid lines every 50px
                    for y in stride(from: 0, through: size.height, by: 50) {
                        var path = Path()
                        path.move(to: CGPoint(x: 0, y: y))
                        path.addLine(to: CGPoint(x: size.width, y: y))
                        context.stroke(path, with: .color(.cyan.opacity(0.2)), lineWidth: 1)
                    }
                    
                    // Draw safe area guide
                    let safeAreaInset: CGFloat = 12
                    var rect = Path()
                    rect.addRect(CGRect(x: safeAreaInset, y: safeAreaInset, 
                                       width: size.width - safeAreaInset * 2, 
                                       height: size.height - safeAreaInset * 2))
                    context.stroke(rect, with: .color(.yellow.opacity(0.3)), lineWidth: 2)
                }
                .pointerEvents(.none)
            }
        }
        .onKeyPress(.space) { _ in
            showDebug.toggle()
            return .handled
        }
    }
}

#Preview {
    DebugOverlay()
}
