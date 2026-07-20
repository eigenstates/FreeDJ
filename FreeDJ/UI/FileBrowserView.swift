import SwiftUI

struct FileBrowserView: View {
    @ObservedObject var deck: DeckController
    @Environment(\.dismiss) private var dismiss
    
    @State private var items: [(name: String, url: URL, isDir: Bool)] = []
    @State private var currentURL = URL(fileURLWithPath: "/Users")
    
    private let audioExts = Set(["mp3", "wav", "aiff", "aif", "flac", "aac", "m4a", "ape"])
    
    var body: some View {
        VStack(spacing: 0) {
            // Breadcrumb navigation
            HStack(spacing: 8) {
                Button(action: { goToParent() }) {
                    Image(systemName: "chevron.left")
                        .font(.caption)
                }
                .disabled(currentURL.path == getRootURL().path)
                
                Text(currentURL.lastPathComponent)
                    .font(.caption)
                    .foregroundStyle(.gray)
                
                Spacer()
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 6)
            .background(Color(white: 0.08))
            
            // File listing
            if items.isEmpty {
                VStack(spacing: 8) {
                    Text("No audio files here")
                        .foregroundStyle(.gray)
                    Text(currentURL.path)
                        .font(.caption2)
                        .foregroundStyle(.gray.opacity(0.6))
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    VStack(spacing: 0) {
                        ForEach(items, id: \.url) { item in
                            VStack(spacing: 0) {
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
                                .padding(.horizontal, 12)
                                .padding(.vertical, 10)
                                .frame(maxWidth: .infinity, alignment: .leading)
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
                                
                                Divider()
                                    .opacity(0.2)
                            }
                        }
                    }
                }
            }
        }
        .onAppear {
            if items.isEmpty {
                let root = getRootURL()
                currentURL = root
                scanDirectory()
            }
        }
    }
    
    private func getRootURL() -> URL {
        UserDefaults.standard.url(forKey: "FreeDJ.musicRoot") ?? 
            FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Music")
    }
    
    private func goToParent() {
        let root = getRootURL()
        if currentURL.path != root.path {
            currentURL = currentURL.deletingLastPathComponent()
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
        } catch {
            items = []
        }
    }
}

