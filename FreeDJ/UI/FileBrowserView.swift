import SwiftUI

struct FileBrowserView: View {
    @ObservedObject var deck: DeckController
    @Environment(\.dismiss) private var dismiss
    
    @State private var items: [(name: String, url: URL, isDir: Bool)] = []
    @State private var currentURL = URL(fileURLWithPath: "/Users")
    @State private var errorMsg = ""
    
    private let audioExts = Set(["mp3", "wav", "aiff", "aif", "flac", "aac", "m4a", "ape"])
    
    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                HStack {
                    Button("📁 \(currentURL.lastPathComponent)") {
                        chooseRootFolder()
                    }
                    .buttonStyle(.plain)
                    .font(.caption)
                    Spacer()
                    if !errorMsg.isEmpty {
                        Text(errorMsg).font(.caption2).foregroundStyle(.red)
                    }
                }
                .padding(8)
                .background(Color(white: 0.08))
                
                if items.isEmpty {
                    VStack(spacing: 8) {
                        Text("No items found")
                            .foregroundStyle(.gray)
                        Text(currentURL.path)
                            .font(.caption2)
                            .foregroundStyle(.gray.opacity(0.6))
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(Color(white: 0.1))
                } else {
                    List(items, id: \.url) { item in
                        HStack(spacing: 12) {
                            if item.isDir {
                                Image(systemName: "folder.fill")
                                    .foregroundStyle(.yellow)
                                    .frame(width: 16)
                                Text(item.name)
                                Spacer()
                                Image(systemName: "chevron.right")
                                    .font(.caption)
                                    .foregroundStyle(.gray)
                            } else {
                                Image(systemName: "music.note")
                                    .foregroundStyle(.cyan)
                                    .frame(width: 16)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(item.url.deletingPathExtension().lastPathComponent)
                                        .lineLimit(1)
                                    Text(item.url.pathExtension.uppercased())
                                        .font(.caption2)
                                        .foregroundStyle(.gray)
                                }
                                Spacer()
                            }
                        }
                        .contentShape(Rectangle())
                        .onTapGesture {
                            if item.isDir {
                                currentURL = item.url
                                scanDirectory()
                            } else {
                                deck.load(url: item.url)
                                dismiss()
                            }
                        }
                    }
                    .listStyle(.plain)
                }
            }
            .navigationTitle("Browse Files")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
        .onAppear {
            let root = UserDefaults.standard.url(forKey: "FreeDJ.musicRoot") ?? 
                FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Music")
            currentURL = root
            scanDirectory()
        }
    }
    
    private func scanDirectory() {
        var dirItems: [(name: String, url: URL, isDir: Bool)] = []
        var audioItems: [(name: String, url: URL, isDir: Bool)] = []
        
        do {
            let contents = try FileManager.default.contentsOfDirectory(
                at: currentURL,
                includingPropertiesForKeys: [.isDirectoryKey],
                options: [.skipsHiddenFiles]
            )
            
            for item in contents.sorted(by: { $0.lastPathComponent.lowercased() < $1.lastPathComponent.lowercased() }) {
                var isDir: ObjCBool = false
                FileManager.default.fileExists(atPath: item.path, isDirectory: &isDir)
                
                if isDir.boolValue {
                    dirItems.append((name: item.lastPathComponent, url: item, isDir: true))
                } else {
                    let ext = item.pathExtension.lowercased()
                    if audioExts.contains(ext) {
                        audioItems.append((name: item.lastPathComponent, url: item, isDir: false))
                    }
                }
            }
            
            items = dirItems + audioItems
            errorMsg = ""
        } catch {
            items = []
            errorMsg = error.localizedDescription
        }
    }
    
    #if os(macOS)
    private func chooseRootFolder() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.canCreateDirectories = false
        panel.allowsMultipleSelection = false
        panel.title = "Select root directory"
        
        panel.begin { response in
            guard response == .OK, let url = panel.url else { return }
            UserDefaults.standard.set(url, forKey: "FreeDJ.musicRoot")
            currentURL = url
            scanDirectory()
        }
    }
    #endif
}

