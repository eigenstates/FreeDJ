import Foundation

// MARK: - File Browser MIDI State Manager
class FileBrowserMIDIState: ObservableObject {
    var scrollCallback: ((Int) -> Void)?  // direction: -1 (up) or +1 (down)
    var selectCallback: (() -> Void)?
    
    func scroll(direction: Int) {
        scrollCallback?(direction)
    }
    
    func select() {
        selectCallback?()
    }
}
