import SwiftUI

/// Invisible view that captures keyboard events on macOS / iPadOS hardware keyboard.
struct KeyboardHandler: View {
    var mapper: ControlMapper
    var deckA: DeckController
    var deckB: DeckController
    @Binding var crossfader: Float

    var body: some View {
        PlatformKeyCapture(mapper: mapper, deckA: deckA, deckB: deckB, crossfader: $crossfader)
            .frame(width: 0, height: 0)
            .opacity(0.01)
    }
}

#if os(iOS)
struct PlatformKeyCapture: UIViewRepresentable {
    var mapper: ControlMapper
    var deckA: DeckController
    var deckB: DeckController
    @Binding var crossfader: Float

    func makeUIView(context: Context) -> KeyCaptureView {
        KeyCaptureView(mapper: mapper, deckA: deckA, deckB: deckB, crossfader: $crossfader)
    }

    func updateUIView(_ uiView: KeyCaptureView, context: Context) {}
}

final class KeyCaptureView: UIView {
    var mapper: ControlMapper
    var deckA: DeckController
    var deckB: DeckController
    var crossfader: Binding<Float>

    init(mapper: ControlMapper, deckA: DeckController, deckB: DeckController, crossfader: Binding<Float>) {
        self.mapper = mapper
        self.deckA = deckA
        self.deckB = deckB
        self.crossfader = crossfader
        super.init(frame: .zero)
    }
    required init?(coder: NSCoder) { fatalError() }

    override var canBecomeFirstResponder: Bool { true }

    override func pressesBegan(_ presses: Set<UIPress>, with event: UIPressesEvent?) {
        for press in presses {
            guard let key = press.key else { continue }
            let char = key.charactersIgnoringModifiers ?? ""
            let source: MappingSource
            switch key.keyCode {
            case .keyboardLeftArrow:  source = .key("ArrowLeft")
            case .keyboardRightArrow: source = .key("ArrowRight")
            default:                  source = .key(char)
            }
            var cf = crossfader.wrappedValue
            mapper.handle(source: source, deckA: deckA, deckB: deckB, crossfader: &cf)
            crossfader.wrappedValue = cf
        }
    }
}
#else
struct PlatformKeyCapture: NSViewRepresentable {
    var mapper: ControlMapper
    var deckA: DeckController
    var deckB: DeckController
    @Binding var crossfader: Float

    func makeNSView(context: Context) -> KeyCaptureNSView {
        KeyCaptureNSView(mapper: mapper, deckA: deckA, deckB: deckB, crossfader: $crossfader)
    }

    func updateNSView(_ nsView: KeyCaptureNSView, context: Context) {}
}

final class KeyCaptureNSView: NSView {
    var mapper: ControlMapper
    var deckA: DeckController
    var deckB: DeckController
    var crossfader: Binding<Float>

    init(mapper: ControlMapper, deckA: DeckController, deckB: DeckController, crossfader: Binding<Float>) {
        self.mapper = mapper
        self.deckA = deckA
        self.deckB = deckB
        self.crossfader = crossfader
        super.init(frame: .zero)
    }
    required init?(coder: NSCoder) { fatalError() }

    override var acceptsFirstResponder: Bool { true }

    override func keyDown(with event: NSEvent) {
        let key: String
        switch event.keyCode {
        case 123: key = "ArrowLeft"
        case 124: key = "ArrowRight"
        default:  key = event.charactersIgnoringModifiers ?? ""
        }
        let source = MappingSource.key(key)
        var cf = crossfader.wrappedValue
        mapper.handle(source: source, deckA: deckA, deckB: deckB, crossfader: &cf)
        crossfader.wrappedValue = cf
    }
}
#endif
