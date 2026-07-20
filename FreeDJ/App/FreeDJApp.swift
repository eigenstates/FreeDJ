import SwiftUI

@main
struct FreeDJApp: App {
    @StateObject private var audioEngine = AudioEngine()

    var body: some Scene {
        WindowGroup {
            ContentView(audioEngine: audioEngine)
                .environmentObject(audioEngine)
#if os(macOS)
                .frame(minWidth: 1100, minHeight: 700)
#endif
        }
#if os(macOS)
        .windowStyle(.hiddenTitleBar)
        .commands {
            CommandGroup(replacing: .newItem) {}
            CommandGroup(after: .newItem) {
                Button("Open File for Deck A…") {
                    NotificationCenter.default.post(name: .openFileDeckA, object: nil)
                }
                .keyboardShortcut("o", modifiers: .command)

                Button("Open File for Deck B…") {
                    NotificationCenter.default.post(name: .openFileDeckB, object: nil)
                }
                .keyboardShortcut("o", modifiers: [.command, .shift])
            }
        }
#endif
    }
}

extension Notification.Name {
    static let openFileDeckA = Notification.Name("openFileDeckA")
    static let openFileDeckB = Notification.Name("openFileDeckB")
}
