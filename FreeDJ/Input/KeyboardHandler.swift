import SwiftUI

#if os(macOS)
import AppKit

/// Modifier to handle keyboard events globally on macOS
struct KeyboardEventModifier: ViewModifier {
    var mapper: ControlMapper
    var deckA: DeckController
    var deckB: DeckController
    @Binding var crossfader: Float
    var onFileBrowserBack: (() -> Void)?
    var openBrowserA: () -> Void
    var openBrowserB: () -> Void
    var sheetIsOpen: Bool
    
    @State private var eventMonitor: Any?
    
    func body(content: Content) -> some View {
        content
            .onAppear {
                setupKeyboardMonitoring()
            }
            .onDisappear {
                if let monitor = eventMonitor {
                    NSEvent.removeMonitor(monitor)
                }
            }
    }
    
    private func setupKeyboardMonitoring() {
        eventMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            // Don't process keypresses when a sheet is open
            if sheetIsOpen {
                return event
            }
            
            // Check if any modifier keys are held (Command, Control, Option, Shift)
            let modifierFlags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
            if modifierFlags.contains(.command) || modifierFlags.contains(.control) || 
               modifierFlags.contains(.option) || modifierFlags.contains(.shift) {
                return event
            }
            
            let key: String
            switch event.keyCode {
            case 123: key = "ArrowLeft"
            case 124: key = "ArrowRight"
            default:  key = event.charactersIgnoringModifiers ?? ""
            }
            
            let source = MappingSource.key(key)
            var cf = crossfader
            mapper.handle(source: source, deckA: deckA, deckB: deckB, crossfader: &cf,
                         onFileBrowserBack: onFileBrowserBack ?? {}, 
                         openBrowserA: openBrowserA, openBrowserB: openBrowserB)
            crossfader = cf
            
            // Return nil to allow the event to continue propagating
            return nil
        } as AnyObject
    }
}

extension View {
    func keyboardHandler(mapper: ControlMapper, deckA: DeckController, deckB: DeckController,
                        crossfader: Binding<Float>, onFileBrowserBack: @escaping () -> Void = {},
                        openBrowserA: @escaping () -> Void = {},
                        openBrowserB: @escaping () -> Void = {}, sheetIsOpen: Bool = false) -> some View {
        modifier(KeyboardEventModifier(mapper: mapper, deckA: deckA, deckB: deckB, crossfader: crossfader,
                                      onFileBrowserBack: onFileBrowserBack,
                                      openBrowserA: openBrowserA, openBrowserB: openBrowserB,
                                      sheetIsOpen: sheetIsOpen))
    }
}

#else

extension View {
    func keyboardHandler(mapper: ControlMapper, deckA: DeckController, deckB: DeckController,
                        crossfader: Binding<Float>, openBrowserA: @escaping () -> Void = {},
                        openBrowserB: @escaping () -> Void = {}, sheetIsOpen: Bool = false) -> some View {
        self
    }
}

#endif
