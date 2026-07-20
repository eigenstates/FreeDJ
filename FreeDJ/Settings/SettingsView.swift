import SwiftUI

struct SettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @StateObject private var mapper = ControlMapper()

    var body: some View {
        NavigationStack {
            Form {
#if os(macOS)
                Section("Music Library") {
                    HStack {
                        let root = UserDefaults.standard.url(forKey: "FreeDJ.musicRoot")?.path ?? "~/Music"
                        Text(root)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                            .truncationMode(.head)
                        Spacer()
                        Button("Change…") { chooseMusicFolder() }
                    }
                }
#endif
#if os(iOS)
                Section("Music Library") {
                    Text("Music files are loaded from your Documents folder or via the Files app browser.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
#endif
                Section("Controls") {
                    Button("Reset All Mappings to Defaults", role: .destructive) {
                        mapper.resetToDefaults()
                    }
                }

                Section("About") {
                    LabeledContent("Version", value: appVersion)
                    LabeledContent("Build",   value: buildNumber)
                }
            }
            .navigationTitle("Settings")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
        .preferredColorScheme(.dark)
#if os(macOS)
        .frame(minWidth: 400, minHeight: 300)
#endif
    }

    private var appVersion: String {
        Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0"
    }
    private var buildNumber: String {
        Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "1"
    }

#if os(macOS)
    private func chooseMusicFolder() {
        let panel = NSOpenPanel()
        panel.canChooseFiles       = false
        panel.canChooseDirectories = true
        panel.begin { response in
            if response == .OK, let url = panel.url {
                UserDefaults.standard.set(url, forKey: "FreeDJ.musicRoot")
            }
        }
    }
#endif
}
