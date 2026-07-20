import SwiftUI

/// Platform-aware audio file browser: tree view and flat list, with configurable root.
struct FileBrowserView: View {
    @ObservedObject var deck: DeckController
    @Environment(\.dismiss) private var dismiss

    @StateObject private var model = FileBrowserModel()
    @State private var viewMode: ViewMode = .tree

    enum ViewMode: String, CaseIterable {
        case tree = "Tree"
        case list = "List"
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                Picker("View", selection: $viewMode) {
                    ForEach(ViewMode.allCases, id: \.self) { Text($0.rawValue) }
                }
                .pickerStyle(.segmented)
                .padding()

                if model.isScanning {
                    ProgressView("Scanning…")
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    Group {
                        if viewMode == .tree {
                            TreeView(items: model.treeItems) { url in load(url) }
                        } else {
                            FlatListView(files: model.flatFiles, sortOrder: $model.sortOrder) { url in load(url) }
                        }
                    }
                }
            }
            .navigationTitle("Browse Files")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
#if os(macOS)
                ToolbarItem(placement: .primaryAction) {
                    Button("Change Folder") { model.changeRootFolder() }
                }
#endif
            }
        }
        .onAppear { model.scan() }
        .preferredColorScheme(.dark)
    }

    private func load(_ url: URL) {
        deck.load(url: url)
        dismiss()
    }
}

// MARK: - Tree view

private struct TreeView: View {
    var items: [FileBrowserModel.TreeItem]
    var onSelect: (URL) -> Void

    var body: some View {
        List(items, children: \.children) { item in
            HStack {
                Image(systemName: item.isDirectory ? "folder.fill" : "music.note")
                    .foregroundStyle(item.isDirectory ? .yellow : .white)
                Text(item.name)
                    .font(.system(size: 13))
                    .foregroundStyle(item.isDirectory ? .white : .white.opacity(0.85))
                Spacer()
                if !item.isDirectory {
                    Text(item.ext.uppercased())
                        .font(.system(size: 10, weight: .medium, design: .monospaced))
                        .foregroundStyle(.gray)
                }
            }
            .contentShape(Rectangle())
            .onTapGesture {
                if !item.isDirectory { onSelect(item.url) }
            }
        }
        .listStyle(.plain)
        .background(Color(white: 0.1))
    }
}

// MARK: - Flat list view

private struct FlatListView: View {
    var files: [FileBrowserModel.AudioFileEntry]
    @Binding var sortOrder: FileBrowserModel.SortOrder
    var onSelect: (URL) -> Void

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text("Sort:")
                    .font(.caption)
                    .foregroundStyle(.gray)
                Picker("Sort", selection: $sortOrder) {
                    Text("Name").tag(FileBrowserModel.SortOrder.name)
                    Text("Date").tag(FileBrowserModel.SortOrder.date)
                }
                .pickerStyle(.segmented)
                .frame(width: 160)
                Spacer()
            }
            .padding(.horizontal)
            .padding(.bottom, 4)

            List(files) { entry in
                HStack {
                    Image(systemName: "music.note")
                        .foregroundStyle(.white.opacity(0.6))
                    Text(entry.name)
                        .font(.system(size: 13))
                    Spacer()
                    Text(entry.ext.uppercased())
                        .font(.system(size: 10, weight: .medium, design: .monospaced))
                        .foregroundStyle(.gray)
                }
                .contentShape(Rectangle())
                .onTapGesture { onSelect(entry.url) }
            }
            .listStyle(.plain)
        }
    }
}

// MARK: - FileBrowserModel

@MainActor
final class FileBrowserModel: ObservableObject {

    struct TreeItem: Identifiable {
        var id = UUID()
        var name: String
        var url: URL
        var ext: String = ""
        var isDirectory: Bool
        var children: [TreeItem]?
    }

    struct AudioFileEntry: Identifiable {
        var id = UUID()
        var name: String
        var url: URL
        var ext: String
        var modDate: Date
    }

    enum SortOrder { case name, date }

    @Published var treeItems: [TreeItem] = []
    @Published var flatFiles:  [AudioFileEntry] = []
    @Published var isScanning  = false
    @Published var sortOrder: SortOrder = .name {
        didSet { sortFlatList() }
    }

    private var rootURL: URL

    init() {
        self.rootURL = Self.defaultRoot()
    }

    static func defaultRoot() -> URL {
#if os(macOS)
        let saved = UserDefaults.standard.url(forKey: "FreeDJ.musicRoot")
        return saved ?? FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Music")
#else
        return FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first!
#endif
    }

    func scan() {
        isScanning = true
        let (tree, flat) = Self.buildTree(root: rootURL)
        treeItems = tree
        flatFiles = flat
        sortFlatList()
        isScanning = false
    }

    private func sortFlatList() {
        switch sortOrder {
        case .name: flatFiles.sort { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
        case .date: flatFiles.sort { $0.modDate > $1.modDate }
        }
    }

    private static let audioExtensions: Set<String> = ["mp3","wav","aiff","aif","flac","aac","m4a","caf"]

    private static func buildTree(root: URL) -> ([TreeItem], [AudioFileEntry]) {
        var flat: [AudioFileEntry] = []
        let tree = buildTreeItem(url: root, flat: &flat)
        return (tree?.children ?? [], flat)
    }

    private static func buildTreeItem(url: URL, flat: inout [AudioFileEntry]) -> TreeItem? {
        var isDir: ObjCBool = false
        guard FileManager.default.fileExists(atPath: url.path, isDirectory: &isDir) else { return nil }

        if isDir.boolValue {
            let contents = (try? FileManager.default.contentsOfDirectory(
                at: url, includingPropertiesForKeys: [.isDirectoryKey, .contentModificationDateKey],
                options: [.skipsHiddenFiles])) ?? []
            var children: [TreeItem] = []
            for child in contents.sorted(by: { $0.lastPathComponent < $1.lastPathComponent }) {
                if let item = buildTreeItem(url: child, flat: &flat) {
                    children.append(item)
                }
            }
            return TreeItem(name: url.lastPathComponent, url: url, isDirectory: true, children: children.isEmpty ? nil : children)
        } else {
            let ext = url.pathExtension.lowercased()
            guard audioExtensions.contains(ext) else { return nil }
            let modDate = (try? url.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate ?? .distantPast
            let entry = AudioFileEntry(name: url.deletingPathExtension().lastPathComponent, url: url, ext: ext, modDate: modDate)
            flat.append(entry)
            return TreeItem(name: url.lastPathComponent, url: url, ext: ext, isDirectory: false)
        }
    }

#if os(macOS)
    func changeRootFolder() {
        let panel = NSOpenPanel()
        panel.canChooseFiles      = false
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = false
        panel.begin { [weak self] response in
            guard let self, response == .OK, let url = panel.url else { return }
            UserDefaults.standard.set(url, forKey: "FreeDJ.musicRoot")
            self.rootURL = url
            self.scan()
        }
    }
#endif
}
