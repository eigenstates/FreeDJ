import SwiftUI

/// Browsable directory navigator - shows subdirectories and audio files
struct FileBrowserView: View {
    @ObservedObject var deck: DeckController
    @Environment(\.dismiss) private var dismiss
    
    @State private var items: [(name: String, url: URL, isDir: Bool)] = []
    @State private var isLoading = false
    @State private var currentURL: URL
    @State private var breadcrumbs: [URL] = []
    
    init(deck: DeckController) {
        self.deck = deck
        let rootURL = UserDefaults.standard.url(forKey: "FreeDJ.musicRoot") ?? 
            FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Music")
        _currentURL = State(initialValue: rootURL)
    }
    
    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                // Breadcrumb navigation
                HStack(spacing: 8) {
                    Button(action: { navigateToRoot() }) {
                        Image(systemName: "house.fill")
                            .foregroundStyle(.cyan)
                    }
                    .buttonStyle(.plain)
                    
                    ForEach(breadcrumbs.indices, id: \.self) { idx in
                        HStack(spacing: 4) {
                            Image(systemName: "chevron.right")
                                .foregroundStyle(.gray)
                                .font(.caption2)
                            Button(breadcrumbs[idx].lastPathComponent) {
                                navigateTo(breadcrumbs[idx])
                            }
                            .font(.caption)
                            .foregroundStyle(.cyan)
                        }
                    }
                    
                    Spacer()
                    
                    #if os(macOS)
                    Button("Change Root…") { chooseRootFolder() }
                        .font(.caption)
                        .buttonStyle(.bordered)
                    #endif
                }
                .padding(.horizontal)
                .padding(.vertical, 8)
                .background(Color(white: 0.08))
                
                // Main content: directories and audio files
                if isLoading {
                    VStack(spacing: 12) {
                        ProgressView()
                        Text("Loading…")
                            .font(.caption)
                            .foregroundStyle(.gray)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else if items.isEmpty {
                    VStack(spacing: 12) {
                        Text("No items")
                            .foregroundStyle(.gray)
                        Text(currentURL.path)
                            .font(.caption2)
                            .foregroundStyle(.gray.opacity(0.6))
                            .lineLimit(2)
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
                                    .font(.system(size: 13))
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
                                        .font(.system(size: 13))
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
                                navigateTo(item.url)
                            } else {
                                deck.load(url: item.url)
                                dismiss()
                            }
                        }
                    }
                    .listStyle(.plain)
                }
            }
            .navigationTitle("Browse Audio Files")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
        }
        .preferredColorScheme(.dark)
        .onAppear {
            loadContents(of: currentURL)
        }
    }
    
    private func loadContents(of url: URL) {
        print("[FileBrowser] Loading: \(url.path)")
        isLoading = true
        
        DispatchQueue.global(qos: .userInitiated).async {
            let audioExts = Set(["mp3", "wav", "aiff", "aif", "flac", "aac", "m4a", "ape"])
            var dirItems: [(name: String, url: URL, isDir: Bool)] = []
            var audioItems: [(name: String, url: URL, isDir: Bool)] = []
            
            do {
                let contents = try FileManager.default.contentsOfDirectory(
                    at: url,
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
                
                DispatchQueue.main.async {
                    self.items = dirItems + audioItems
                    self.isLoading = false
                    print("[FileBrowser] Found: \(dirItems.count) dirs, \(audioItems.count) audio files")
                }
            } catch {
                print("[FileBrowser] Error: \(error.localizedDescription)")
                DispatchQueue.main.async {
                    self.items = []
                    self.isLoading = false
                }
            }
        }
    }
    
    private func navigateTo(_ url: URL) {
        print("[FileBrowser] Navigate to: \(url.path)")
        currentURL = url
        
        // Update breadcrumbs: path from root to current
        let rootURL = UserDefaults.standard.url(forKey: "FreeDJ.musicRoot") ?? 
            FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Music")
        
        var path = url
        var crumbs: [URL] = []
        
        while path != rootURL && path.path != "/" {
            crumbs.insert(path, at: 0)
            path = path.deletingLastPathComponent()
        }
        
        breadcrumbs = crumbs
        loadContents(of: url)
    }
    
    private func navigateToRoot() {
        let rootURL = UserDefaults.standard.url(forKey: "FreeDJ.musicRoot") ?? 
            FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Music")
        currentURL = rootURL
        breadcrumbs = []
        loadContents(of: rootURL)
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
            print("[FileBrowser] User selected root: \(url.path)")
            UserDefaults.standard.set(url, forKey: "FreeDJ.musicRoot")
            navigateToRoot()
        }
    }
    #endif
}

