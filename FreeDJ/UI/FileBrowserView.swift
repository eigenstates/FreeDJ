import SwiftUI

/// Simplified direct file browser - lists audio files from selected directory
struct FileBrowserView: View {
    @ObservedObject var deck: DeckController
    @Environment(\.dismiss) private var dismiss
    
    @State private var files: [URL] = []
    @State private var isLoading = false
    @State private var currentFolder = "Music"
    @State private var currentPath = ""
    
    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                HStack(spacing: 12) {
                    Text("📁 \(currentFolder)")
                        .font(.caption)
                        .foregroundStyle(.white)
                    Spacer()
                    #if os(macOS)
                    Button("Change…") { changeFolder() }
                        .font(.caption)
                        .buttonStyle(.bordered)
                    #endif
                }
                .padding()
                .background(Color(white: 0.08))
                
                if isLoading {
                    VStack(spacing: 12) {
                        ProgressView()
                        Text("Scanning for audio files…")
                            .font(.caption)
                            .foregroundStyle(.gray)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else if files.isEmpty {
                    VStack(spacing: 12) {
                        Text("No audio files")
                            .foregroundStyle(.gray)
                        if !currentPath.isEmpty {
                            Text(currentPath)
                                .font(.caption2)
                                .foregroundStyle(.gray.opacity(0.6))
                                .lineLimit(3)
                        }
                        #if os(macOS)
                        Button("Select Different Folder…") { changeFolder() }
                            .buttonStyle(.bordered)
                            .padding(.top, 8)
                        #endif
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(Color(white: 0.1))
                } else {
                    List(files, id: \.self) { url in
                        HStack(spacing: 12) {
                            Image(systemName: "music.note")
                                .foregroundStyle(.cyan)
                                .frame(width: 16)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(url.deletingPathExtension().lastPathComponent)
                                    .lineLimit(1)
                                    .font(.system(size: 13))
                                Text(url.pathExtension.uppercased())
                                    .font(.caption2)
                                    .foregroundStyle(.gray)
                            }
                            Spacer()
                        }
                        .contentShape(Rectangle())
                        .onTapGesture {
                            print("[FileBrowser] Selected: \(url.lastPathComponent)")
                            deck.load(url: url)
                            dismiss()
                        }
                    }
                    .listStyle(.plain)
                }
            }
            .navigationTitle("Select Audio File")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
        }
        .preferredColorScheme(.dark)
        .onAppear {
            let rootURL = UserDefaults.standard.url(forKey: "FreeDJ.musicRoot") ?? 
                FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Music")
            loadFiles(from: rootURL)
        }
    }
    
    private func loadFiles(from url: URL) {
        print("[FileBrowser] Loading files from: \(url.path)")
        isLoading = true
        currentFolder = url.lastPathComponent
        currentPath = url.path
        
        DispatchQueue.global(qos: .userInitiated).async {
            let audioExts = Set(["mp3", "wav", "aiff", "aif", "flac", "aac", "m4a", "ape"])
            
            do {
                let contents = try FileManager.default.contentsOfDirectory(
                    at: url,
                    includingPropertiesForKeys: nil,
                    options: [.skipsHiddenFiles]
                )
                
                let audioFiles = contents
                    .filter { url in
                        let ext = url.pathExtension.lowercased()
                        return audioExts.contains(ext)
                    }
                    .sorted { $0.lastPathComponent.lowercased() < $1.lastPathComponent.lowercased() }
                
                DispatchQueue.main.async {
                    self.files = audioFiles
                    self.isLoading = false
                    print("[FileBrowser] Found \(audioFiles.count) audio files")
                    for file in audioFiles.prefix(3) {
                        print("[FileBrowser]   - \(file.lastPathComponent)")
                    }
                }
            } catch {
                print("[FileBrowser] Error: \(error.localizedDescription)")
                DispatchQueue.main.async {
                    self.isLoading = false
                    self.files = []
                }
            }
        }
    }
    
    #if os(macOS)
    private func changeFolder() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.canCreateDirectories = false
        panel.allowsMultipleSelection = false
        panel.title = "Select folder with audio files"
        
        panel.begin { response in
            guard response == .OK, let selectedURL = panel.url else { return }
            print("[FileBrowser] User selected: \(selectedURL.path)")
            UserDefaults.standard.set(selectedURL, forKey: "FreeDJ.musicRoot")
            loadFiles(from: selectedURL)
        }
    }
    #endif
}

