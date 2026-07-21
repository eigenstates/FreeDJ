import SwiftUI

/// Renders waveform peaks as vertical lines with beat markers and a draggable playhead.
struct WaveformView: View {

    @ObservedObject var data: WaveformData
    @ObservedObject var deck: DeckController
    let accentColor: Color

    @State private var isDraggingPlayhead = false

    var body: some View {
        GeometryReader { geo in
            ZStack {
                // Background
                Color.black

                if data.peaks.isEmpty {
                    if deck.isLoading {
                        VStack(spacing: 6) {
                            ProgressView()
                                .scaleEffect(0.8)
                            Text("Loading — \(deck.fileName.isEmpty ? "file" : deck.fileName)")
                                .foregroundStyle(.gray)
                                .font(.caption)
                                .lineLimit(1)
                                .truncationMode(.middle)
                                .padding(.horizontal, 12)
                        }
                    } else if data.isProcessingWaveform {
                        VStack(spacing: 6) {
                            ProgressView()
                                .scaleEffect(0.8)
                            Text("Processing waveform")
                                .foregroundStyle(.gray)
                                .font(.caption)
                        }
                    } else {
                        Text("No file loaded")
                            .foregroundStyle(.gray)
                            .font(.caption)
                    }
                } else {
                    ZStack(alignment: .bottomLeading) {
                        Canvas { context, size in
                            drawWaveform(context: context, size: size)
                            // Beat markers commented out — preserved for future use
                            // drawBeatMarkers(context: context, size: size)
                            drawPlayhead(context: context, size: size)
                        }
                        .gesture(playheadDrag(in: geo.size))
                        
                        // Time overlays
                        HStack {
                            // Elapsed time (left)
                            Text(formatTime(deck.currentPosition))
                                .font(.system(size: 11))
                                .foregroundStyle(.white.opacity(0.85))
                                .padding(.leading, 8)
                                .padding(.bottom, 4)
                            
                            Spacer()
                            
                            // Time remaining (right)
                            let remaining = max(0, deck.duration - deck.currentPosition)
                            Text("-\(formatTime(remaining))")
                                .font(.system(size: 11))
                                .foregroundStyle(.white.opacity(0.85))
                                .padding(.trailing, 8)
                                .padding(.bottom, 4)
                        }
                    }
                }
            }
        }
        .clipped()
    }

    // MARK: - Drawing

    private func drawWaveform(context: GraphicsContext, size: CGSize) {
        let count  = data.peaks.count
        guard count > 0 else { return }
        let xStep  = size.width / CGFloat(count)
        let midY   = size.height / 2

        for (i, peak) in data.peaks.enumerated() {
            let x      = CGFloat(i) * xStep + xStep / 2
            let height = CGFloat(peak) * midY * 0.9
            let path   = Path { p in
                p.move(to: CGPoint(x: x, y: midY - height))
                p.addLine(to: CGPoint(x: x, y: midY + height))
            }
            context.stroke(path, with: .color(accentColor.opacity(0.7)), lineWidth: max(1, xStep * 0.6))
        }
    }

    private func drawBeatMarkers(context: GraphicsContext, size: CGSize) {
        for fraction in data.beatFractions {
            let x    = CGFloat(fraction) * size.width
            let path = Path { p in
                p.move(to: CGPoint(x: x, y: 0))
                p.addLine(to: CGPoint(x: x, y: size.height))
            }
            context.stroke(path, with: .color(.green.opacity(0.8)), lineWidth: 1.5)
        }
    }

    private func drawPlayhead(context: GraphicsContext, size: CGSize) {
        let x    = CGFloat(data.positionFraction) * size.width
        let path = Path { p in
            p.move(to: CGPoint(x: x, y: 0))
            p.addLine(to: CGPoint(x: x, y: size.height))
        }
        context.stroke(path, with: .color(.white), lineWidth: 2)
    }

    // MARK: - Seek interaction

    private func playheadDrag(in size: CGSize) -> some Gesture {
        DragGesture(minimumDistance: 0)
            .onChanged { value in
                isDraggingPlayhead = true
                seekTo(x: value.location.x, width: size.width)
            }
            .onEnded { _ in isDraggingPlayhead = false }
    }

    private func seekTo(x: CGFloat, width: CGFloat) {
        guard width > 0 else { return }
        let fraction = Double(x / width).clamped(to: 0...1)
        deck.seekTo(fraction: fraction)
    }

    private func formatTime(_ seconds: Double) -> String {
        let totalSeconds = Int(seconds)
        let mins = totalSeconds / 60
        let secs = totalSeconds % 60
        return String(format: "%d:%02d", mins, secs)
    }
}

private extension Double {
    func clamped(to range: ClosedRange<Double>) -> Double { min(max(self, range.lowerBound), range.upperBound) }
}
