import SwiftUI
#if os(macOS)
import CoreAudio
#endif

#if os(macOS)
struct LibraryIndexingView: View {
    @ObservedObject var indexer: AudioLibraryIndexer
    var onComplete: ([IndexedAudioFile]) -> Void
    
    var body: some View {
        VStack(spacing: 20) {
            Text("Indexing Music Library")
                .font(.headline)
            
            VStack(spacing: 12) {
                ProgressView(value: indexer.progress)
                    .tint(.cyan)
                
                HStack {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Current File")
                            .font(.caption)
                            .foregroundStyle(.gray)
                        Text(indexer.currentFile.isEmpty ? "Starting..." : indexer.currentFile)
                            .font(.caption2)
                            .lineLimit(2)
                            .truncationMode(.middle)
                    }
                    Spacer()
                    VStack(alignment: .trailing, spacing: 4) {
                        Text("Progress")
                            .font(.caption)
                            .foregroundStyle(.gray)
                        Text("\(indexer.indexedFiles)/\(indexer.totalFiles)")
                            .font(.caption2)
                    }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(Color(white: 0.08))
                .cornerRadius(6)
            }
            
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass.circle")
                    .foregroundStyle(.cyan)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Building Index")
                        .font(.caption)
                        .fontWeight(.medium)
                    Text("BPM and duration will be analyzed")
                        .font(.caption2)
                        .foregroundStyle(.gray)
                }
                Spacer()
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(Color(white: 0.05))
            .cornerRadius(6)
            
            Spacer()
        }
        .padding(24)
        .frame(minHeight: 280)
        .frame(maxWidth: .infinity)
        .background(Color(white: 0.04))
        .cornerRadius(12)
        .onReceive(Timer.publish(every: 0.1, on: .main, in: .common).autoconnect()) { _ in
            // Monitor isIndexing changes
        }
    }
}
#endif

struct SettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject var controlMapper: ControlMapper
    let midiManager: MIDIInputManager
    @ObservedObject var audioEngine: AudioEngine
    @ObservedObject var libraryIndex: AudioLibraryIndex
    @StateObject private var indexer = AudioLibraryIndexer()
#if os(macOS)
    @ObservedObject private var deviceManager = AudioDeviceManager.shared
#endif
    
    @State private var showIndexing = false
    @State private var showMIDILearning = false
    @State private var showMIDIMappings = false
    @State private var midiLearning: MIDILearningMode?
#if os(iOS)
    @State private var showFolderPicker = false
#endif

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
                    
                    HStack {
                        Text("Indexed Files")
                        Spacer()
                        Text("\(libraryIndex.files.count)")
                            .foregroundStyle(.cyan)
                    }
                    
                    Button(action: startRescan) {
                        HStack {
                            if indexer.isIndexing {
                                ProgressView()
                                    .scaleEffect(0.8, anchor: .center)
                            } else {
                                Image(systemName: "arrow.clockwise")
                            }
                            Text(indexer.isIndexing ? "Rescanning..." : "Rescan Library")
                        }
                    }
                    .disabled(indexer.isIndexing)
                }

                Section("Cue Output") {
                    HStack {
                        Text("Headphone Device")
                        Spacer()
                        Picker("", selection: Binding(
                            get: { AudioDeviceID(UserDefaults.standard.integer(forKey: "FreeDJ.cueOutputDeviceID")) },
                            set: { audioEngine.cueOutput.setOutputDevice($0) }
                        )) {
                            Text("None").tag(AudioDeviceID(0))
                            ForEach(deviceManager.devices) { device in
                                Text(device.name).tag(device.id)
                            }
                        }
                        .labelsHidden()
                        .frame(maxWidth: 200)
                        Button { AudioDeviceManager.shared.refresh() } label: {
                            Image(systemName: "arrow.clockwise").font(.caption)
                        }
                        .buttonStyle(.plain).foregroundStyle(.secondary)
                    }
                    if audioEngine.cueOutput.isAvailable {
                        Label("Cue output active", systemImage: "headphones")
                            .font(.caption).foregroundStyle(.green)
                    } else {
                        Text("Select a device to enable headphone cue monitoring.")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                }
#endif

                Section("Autoplay & Crossfade") {
                    crossfadeRow(label: "Crossfade start",
                                 subtitle: "Seconds before track end to begin crossfade",
                                 key: "FreeDJ.crossfadeStartBefore",
                                 defaultValue: 10, range: 2...30)
                    crossfadeRow(label: "Crossfade duration",
                                 subtitle: "Length of the crossfade transition",
                                 key: "FreeDJ.crossfadeDuration",
                                 defaultValue: 5, range: 1...20)
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Max random playlist size")
                            Text("Tracks added when generating a random playlist")
                                .font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer()
                        let limit = UserDefaults.standard.integer(forKey: "FreeDJ.maxRandomPlaylistSize").nonZero ?? 20
                        Stepper("\(limit)", value: Binding(
                            get: { UserDefaults.standard.integer(forKey: "FreeDJ.maxRandomPlaylistSize").nonZero ?? 20 },
                            set: { UserDefaults.standard.set($0, forKey: "FreeDJ.maxRandomPlaylistSize") }
                        ), in: 1...500)
                        .fixedSize()
                    }
                }

#if os(iOS)
                Section("Music Library") {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Music Folder")
                            Text(IOSMusicRootManager.shared.activeURL?.lastPathComponent
                                 ?? "FreeDJ Library (default)")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                                .truncationMode(.middle)
                        }
                        Spacer()
                        Button("Choose…") { showFolderPicker = true }
                    }

                    HStack {
                        Text("Indexed Files")
                        Spacer()
                        Text("\(libraryIndex.files.count)")
                            .foregroundStyle(.cyan)
                    }

                    Button(action: startRescan) {
                        HStack {
                            if indexer.isIndexing {
                                ProgressView()
                                    .scaleEffect(0.8, anchor: .center)
                            } else {
                                Image(systemName: "arrow.clockwise")
                            }
                            Text(indexer.isIndexing ? "Rescanning..." : "Rescan Library")
                        }
                    }
                    .disabled(indexer.isIndexing)
                }
#endif
                Section("Controls") {
                    Button("Setup MIDI Controller") {
                        midiLearning = MIDILearningMode(mapper: controlMapper, midiManager: midiManager)
                        midiLearning?.startLearning()
                        showMIDILearning = true
                    }
                    
                    Button("Reset All Mappings to Defaults", role: .destructive) {
                        controlMapper.resetToDefaults()
                    }
                }
                
                MIDIMonitorView(mapper: controlMapper, onShowMappings: { showMIDIMappings = true })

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
#if os(macOS)
            .sheet(isPresented: $showIndexing) {
                LibraryIndexingView(indexer: indexer) { indexedFiles in
                    libraryIndex.update(with: indexedFiles)
                    UserDefaults.standard.set(true, forKey: "FreeDJ.libraryIndexed")
                    showIndexing = false
                }
                .interactiveDismissDisabled(indexer.isIndexing)
            }
#else
            .sheet(isPresented: $showIndexing) {
                VStack {
                    Text("Indexing is running in the background")
                        .font(.headline)
                    ProgressView(value: indexer.progress)
                    Text("\(indexer.indexedFiles)/\(indexer.totalFiles) files indexed")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .padding()
            }
#endif
            .sheet(isPresented: $showMIDIMappings) {
                MIDIMappingsListView(mapper: controlMapper)
            }
            .sheet(isPresented: $showMIDILearning) {
                if let learningMode = midiLearning {
                    MIDILearningView(learningMode: learningMode)
                        .onReceive(learningMode.$isLearning) { isLearning in
                            if !isLearning {
                                showMIDILearning = false
                            }
                        }
                }
            }
        }
        .preferredColorScheme(.dark)
#if os(macOS)
        .frame(minWidth: 400, minHeight: 300)
#endif
#if os(iOS)
        .fileImporter(
            isPresented: $showFolderPicker,
            allowedContentTypes: [.folder]
        ) { result in
            if case .success(let url) = result {
                IOSMusicRootManager.shared.setMusicRoot(url)
                startRescan()
            }
        }
#endif
    }
    
    private func startRescan() {
        showIndexing = true
        let musicURL: URL
        #if os(iOS)
        musicURL = IOSMusicRootManager.shared.musicRootURL
        #else
        if let configured = UserDefaults.standard.url(forKey: "FreeDJ.musicRoot") {
            musicURL = configured
        } else {
            musicURL = FileManager.default.urls(for: .musicDirectory, in: .userDomainMask).first
                ?? URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Music")
        }
        #endif
        indexer.startIndexing(from: musicURL, existing: libraryIndex.files) { indexedFiles in
            libraryIndex.update(with: indexedFiles)
            showIndexing = false
        }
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

    @ViewBuilder
    private func crossfadeRow(label: String, subtitle: String, key: String,
                               defaultValue: Double, range: ClosedRange<Double>) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(label)
                Text(subtitle).font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            let current = UserDefaults.standard.double(forKey: key).nonZero ?? defaultValue
            Stepper("\(Int(current)) s", value: Binding(
                get: { UserDefaults.standard.double(forKey: key).nonZero ?? defaultValue },
                set: { UserDefaults.standard.set($0, forKey: key) }
            ), in: range, step: 1)
            .fixedSize()
        }
    }
}

private extension Double {
    var nonZero: Double? { self == 0 ? nil : self }
}
private extension Int {
    var nonZero: Int? { self == 0 ? nil : self }
}

// MARK: - MIDI Learning View

struct MIDILearningView: View {
    @ObservedObject var learningMode: MIDILearningMode
    
    var body: some View {
        VStack(spacing: 20) {
            // Progress
            VStack(alignment: .leading, spacing: 8) {
                Text("MIDI Learning Mode")
                    .font(.title2)
                    .bold()
                
                ProgressView(value: Double(learningMode.currentControlIndex), total: Double(learningMode.controlQueue.count))
                    .tint(.blue)
                
                HStack {
                    Text("Control \(learningMode.currentControlIndex + 1) of \(learningMode.controlQueue.count)")
                        .font(.caption)
                        .foregroundStyle(.gray)
                    Spacer()
                    Text("✓ \(learningMode.successCount) | ⊘ \(learningMode.skipCount)")
                        .font(.caption)
                        .foregroundStyle(.gray)
                }
            }
            
            Divider()
            
            // Current control info
            VStack(alignment: .center, spacing: 12) {
                if let control = learningMode.currentControl {
                    Text("Assign MIDI to:")
                        .font(.caption)
                        .foregroundStyle(.gray)
                    
                    Text(control.displayName)
                        .font(.headline)
                        .bold()
                        .padding()
                        .frame(maxWidth: .infinity)
                        .background(Color.blue.opacity(0.1))
                        .cornerRadius(8)
                    
                    // Control type guidance
                    VStack(alignment: .center, spacing: 8) {
                        if control.controlType == .continuous {
                            HStack(spacing: 8) {
                                Image(systemName: "slider.horizontal.3")
                                    .foregroundStyle(.orange)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("Continuous Control")
                                        .font(.caption)
                                        .fontWeight(.semibold)
                                    Text("Move a knob or fader (0-127)")
                                        .font(.caption2)
                                        .foregroundStyle(.gray)
                                }
                            }
                        } else {
                            HStack(spacing: 8) {
                                Image(systemName: "button.programmable")
                                    .foregroundStyle(.cyan)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("Toggle Control")
                                        .font(.caption)
                                        .fontWeight(.semibold)
                                    Text("Press a button or key")
                                        .font(.caption2)
                                        .foregroundStyle(.gray)
                                }
                            }
                        }
                        Spacer()
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(10)
                    .background(Color.gray.opacity(0.05))
                    .cornerRadius(6)
                }
            }
            
            Spacer()
            
            // MIDI Input Display
            VStack(spacing: 8) {
                if let midi = learningMode.receivedMIDI {
                    VStack(alignment: .center, spacing: 8) {
                        Text("✓ Received:")
                            .font(.caption)
                            .foregroundStyle(.gray)
                        
                        Text(midi)
                            .font(.system(.body, design: .monospaced))
                            .bold()
                            .padding()
                            .frame(maxWidth: .infinity)
                            .background(Color.green.opacity(0.15))
                            .cornerRadius(8)
                        
                        Text("Accept this mapping?")
                            .font(.caption)
                            .foregroundStyle(.gray)
                    }
                } else {
                    VStack(alignment: .center, spacing: 8) {
                        Text("Waiting for MIDI input...")
                            .font(.body)
                            .foregroundStyle(.gray)
                        
                        ProgressView()
                            .scaleEffect(1.2)
                    }
                    .frame(maxWidth: .infinity)
                    .padding()
                    .background(Color.gray.opacity(0.1))
                    .cornerRadius(8)
                }
            }
            
            Spacer()
            
            // Debug section - show all received CC numbers
            if !learningMode.allReceivedCCs.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text("📊 Detected CC Numbers")
                            .font(.caption)
                            .fontWeight(.semibold)
                        Spacer()
                        Text("(\(learningMode.allReceivedCCs.count) unique)")
                            .font(.caption2)
                            .foregroundStyle(.gray)
                    }
                    
                    let sortedCCs = learningMode.allReceivedCCs.sorted()
                    let ccText = sortedCCs.map { String($0) }.joined(separator: ", ")
                    Text(ccText)
                        .font(.caption2)
                        .monospaced()
                        .foregroundStyle(.orange)
                        .lineLimit(2)
                        .truncationMode(.tail)
                    
                    Divider()
                    
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Recent MIDI Events")
                            .font(.caption)
                            .fontWeight(.semibold)
                        
                        ForEach(learningMode.debugMIDILog.prefix(5), id: \.self) { entry in
                            Text(entry)
                                .font(.system(.caption2, design: .monospaced))
                                .foregroundStyle(.cyan)
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(8)
                .background(Color.black.opacity(0.2))
                .cornerRadius(6)
            }
            
            Spacer()
            
            // Action Buttons
            HStack(spacing: 12) {
                Button(action: { learningMode.skipControl() }) {
                    Label("Skip", systemImage: "arrow.forward")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
                
                if learningMode.receivedMIDI != nil {
                    Button(action: { learningMode.rejectMapping() }) {
                        Label("Reject", systemImage: "xmark")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                    
                    Button(action: { learningMode.acceptMapping() }) {
                        Label("Accept", systemImage: "checkmark")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(.green)
                }
            }
        }
        .padding()
        .frame(minWidth: 400, minHeight: 350)
        .alert("Control Already Mapped", isPresented: $learningMode.showDuplicateWarning) {
            Button("Cancel", role: .cancel) {
                learningMode.cancelOverwrite()
            }
            Button("Overwrite", role: .destructive) {
                learningMode.confirmOverwriteMapping()
            }
        } message: {
            Text("This MIDI input is already mapped to another control. Overwrite the existing mapping?")
        }
    }
}

// MARK: - MIDI Monitor View

struct MIDIMonitorView: View {
    @ObservedObject var mapper: ControlMapper
    var onShowMappings: () -> Void
    
    var body: some View {
        Section("MIDI Monitor") {
            VStack(alignment: .leading, spacing: 12) {
                // Last MIDI Received
                VStack(alignment: .leading, spacing: 6) {
                    Text("Last MIDI Input")
                        .font(.caption)
                        .fontWeight(.semibold)
                        .foregroundStyle(.gray)
                    
                    if let last = mapper.lastMIDIReceived {
                        VStack(alignment: .leading, spacing: 4) {
                            HStack(spacing: 12) {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("Control:")
                                        .font(.caption2)
                                        .foregroundStyle(.gray)
                                    Text("CC#\(last.cc) Channel \(last.channel)")
                                        .font(.system(.body, design: .monospaced))
                                        .fontWeight(.semibold)
                                }
                                Spacer()
                                VStack(alignment: .trailing, spacing: 2) {
                                    Text("Value:")
                                        .font(.caption2)
                                        .foregroundStyle(.gray)
                                    Text("\(last.value)/127")
                                        .font(.system(.body, design: .monospaced))
                                        .fontWeight(.semibold)
                                        .foregroundStyle(.cyan)
                                }
                            }
                            
                            Divider()
                            
                            HStack(spacing: 6) {
                                Image(systemName: "checkmark.circle.fill")
                                    .foregroundStyle(.green)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("Mapped to:")
                                        .font(.caption2)
                                        .foregroundStyle(.gray)
                                    Text(last.target)
                                        .font(.caption)
                                        .fontWeight(.semibold)
                                }
                                Spacer()
                            }
                        }
                        .padding(10)
                        .background(Color.green.opacity(0.1))
                        .cornerRadius(6)
                    } else {
                        HStack(spacing: 8) {
                            Image(systemName: "antenna.radiowaves.left.and.right")
                                .foregroundStyle(.orange)
                            Text("Waiting for MIDI input...")
                                .font(.caption)
                                .foregroundStyle(.gray)
                            Spacer()
                        }
                        .padding(10)
                        .background(Color.orange.opacity(0.05))
                        .cornerRadius(6)
                    }
                }
                
                // View All Mappings Button
                if !mapper.midiMappings.isEmpty {
                    Button(action: onShowMappings) {
                        HStack {
                            Image(systemName: "list.number")
                            Text("View MIDI Mappings")
                            Spacer()
                            Text("\(mapper.midiMappings.count)")
                                .font(.caption)
                                .foregroundStyle(.cyan)
                        }
                    }
                }
                
                // Hint text
                HStack(spacing: 6) {
                    Image(systemName: "info.circle")
                        .font(.caption2)
                        .foregroundStyle(.blue)
                    Text("Move your MIDI controller to see live feedback above")
                        .font(.caption2)
                        .foregroundStyle(.blue)
                    Spacer()
                }
                .padding(8)
                .background(Color.blue.opacity(0.05))
                .cornerRadius(4)
            }
        }
    }
}

// MARK: - MIDI Mappings List View
struct MIDIMappingsListView: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject var mapper: ControlMapper
    
    var body: some View {
        NavigationStack {
            List {
                if mapper.midiMappings.isEmpty {
                    VStack(spacing: 12) {
                        Image(systemName: "exclamationmark.circle")
                            .font(.title2)
                            .foregroundStyle(.yellow)
                        Text("No MIDI Mappings")
                            .font(.headline)
                        Text("Use the Settings page to setup your MIDI controller")
                            .font(.caption)
                            .foregroundStyle(.gray)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
                } else {
                    ForEach(mapper.midiMappings, id: \.source) { mapping in
                        HStack(spacing: 12) {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(mapping.source)
                                    .font(.system(.body, design: .monospaced))
                                    .fontWeight(.semibold)
                                    .foregroundStyle(.orange)
                                Text(mapping.target)
                                    .font(.caption)
                                    .foregroundStyle(.cyan)
                            }
                            Spacer()
                            Image(systemName: "checkmark.circle.fill")
                                .foregroundStyle(.green)
                                .opacity(0.6)
                        }
                        .padding(.vertical, 4)
                    }
                }
            }
            .navigationTitle("MIDI Mappings")
#if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
#endif
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
        .preferredColorScheme(.dark)
    }
}

