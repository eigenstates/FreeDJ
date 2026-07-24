import SwiftUI

/// Cycles through all mappable controls, captures the next MIDI/keyboard input, stores it.
struct LearnModeView: View {
    @ObservedObject var mapper: ControlMapper
    @ObservedObject var deckA: DeckController
    @ObservedObject var deckB: DeckController
    @Environment(\.dismiss) private var dismiss

    @StateObject private var midi = MIDIInputManager()
    @State private var currentIndex: Int = 0
    @State private var lastCaptured: String = "Waiting…"
    @State private var finished = false
    @State private var captureInProgress = false  // Debounce flag

    private var controls: [ControlTarget] { ControlTarget.allCases }
    private var currentControl: ControlTarget? {
        guard currentIndex < controls.count else { return nil }
        return controls[currentIndex]
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 24) {
                if finished {
                    VStack(spacing: 12) {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.system(size: 60))
                            .foregroundStyle(.green)
                        Text("All mappings saved!")
                            .font(.title2.bold())
                    }
                    .transition(.scale)
                } else {
                    // Progress indicator
                    ProgressView(value: Double(currentIndex), total: Double(controls.count))
                        .padding(.horizontal)
                    Text("\(currentIndex + 1) of \(controls.count)")
                        .font(.caption)
                        .foregroundStyle(.gray)

                    // Current control
                    if let ctrl = currentControl {
                        VStack(spacing: 8) {
                            Text("Mapping:")
                                .font(.caption)
                                .foregroundStyle(.gray)
                            Text(ctrl.displayName)
                                .font(.title3.bold())

                            // Existing mapping
                            if let existing = mapper.currentSource(for: ctrl) {
                                Text("Current: \(describe(existing))")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }

                            // Capture status
                            Text(lastCaptured)
                                .font(.system(size: 14, design: .monospaced))
                                .foregroundStyle(.yellow)
                                .padding()
                                .background(Color.white.opacity(0.05))
                                .clipShape(RoundedRectangle(cornerRadius: 8))
                        }
                        .padding()
                        .background(Color.white.opacity(0.05))
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                    }

                    // Buttons
                    HStack(spacing: 16) {
                        Button("← Prev") { if currentIndex > 0 { currentIndex -= 1; lastCaptured = "Waiting…" } }
                            .disabled(currentIndex == 0)
                        Button("Clear") {
                            if let ctrl = currentControl { mapper.clearMapping(for: ctrl) }
                            lastCaptured = "Cleared"
                        }
                        Button("Skip →") { advance() }
                    }
                    .buttonStyle(.bordered)
                }
            }
            .padding()
            .navigationTitle("Learn Mode")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Done") { dismiss() }
                }
                ToolbarItem(placement: .primaryAction) {
                    Button("Reset All") { mapper.resetToDefaults() }
                        .foregroundStyle(.red)
                }
            }
        }
        .onAppear { setupMIDICapture() }
        .preferredColorScheme(.dark)
#if os(macOS)
        .frame(minWidth: 400, minHeight: 300)
#endif
    }

    // MARK: - MIDI Capture
    private func setupMIDICapture() {
        midi.onCC = { ch, cc, _ in
            guard !self.captureInProgress, let ctrl = self.currentControl else { return }
            self.captureInProgress = true
            let src = MappingSource.midiCC(channel: ch, cc: cc)
            self.mapper.assign(source: src, to: ctrl)
            self.lastCaptured = "CC#\(cc) ch\(ch)"
            // Don't auto-advance - user must click Skip or use prev/next buttons
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
                self.captureInProgress = false
            }
        }
        midi.onNoteOn = { ch, note, _ in
            guard !self.captureInProgress, let ctrl = self.currentControl else { return }
            self.captureInProgress = true
            let src = MappingSource.midiNote(channel: ch, note: note)
            self.mapper.assign(source: src, to: ctrl)
            self.lastCaptured = "Note \(note) ch\(ch)"
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
                self.captureInProgress = false
            }
        }
        midi.onTransport = { type in
            guard !self.captureInProgress, let ctrl = self.currentControl else { return }
            self.captureInProgress = true
            let src = MappingSource.midiTransport(type: type)
            self.mapper.assign(source: src, to: ctrl)
            self.lastCaptured = "Transport: \(type.rawValue)"
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
                self.captureInProgress = false
            }
        }
    }

    private func advance() {
        if currentIndex < controls.count - 1 {
            currentIndex += 1
            lastCaptured = "Waiting…"
        } else {
            withAnimation { finished = true }
        }
    }

    private func describe(_ source: MappingSource) -> String {
        switch source {
        case .key(let k):                        return "Key: \(k)"
        case .midiCC(let ch, let cc):            return "CC#\(cc) ch\(ch)"
        case .midiNote(let ch, let n):           return "Note \(n) ch\(ch)"
        case .midiTransport(let t):              return "Transport \(t.rawValue)"
        }
    }
}
