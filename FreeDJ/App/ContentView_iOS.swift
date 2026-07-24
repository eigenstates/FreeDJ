import SwiftUI

#if os(iOS)
/// iOS-specific ContentView with landscape orientation and touch controls
struct ContentView_iOS: View {
    let audioEngine: AudioEngine
    @ObservedObject var libraryIndex: AudioLibraryIndex
    let midiManager: MIDIInputManager
    
    @StateObject private var waveformA: WaveformData
    @StateObject private var waveformB: WaveformData
    @StateObject private var beatMatch: BeatMatchController
    @StateObject private var controlMapper = ControlMapper()
    
    @State private var showBrowserA = false
    @State private var showBrowserB = false
    @State private var showSettings = false
    @StateObject private var fileBrowserState = FileBrowserMIDIState()
    
    private let colorA = Color(red: 0.17, green: 0.5, blue: 1.0)
    private let colorB = Color(red: 1.0, green: 0.5, blue: 0.0)
    
    init(audioEngine: AudioEngine, libraryIndex: AudioLibraryIndex, midiManager: MIDIInputManager) {
        self.audioEngine = audioEngine
        self.libraryIndex = libraryIndex
        self.midiManager = midiManager
        _waveformA   = StateObject(wrappedValue: WaveformData(deck: audioEngine.deckA))
        _waveformB   = StateObject(wrappedValue: WaveformData(deck: audioEngine.deckB))
        _beatMatch   = StateObject(wrappedValue: BeatMatchController(deckA: audioEngine.deckA,
                                                                      deckB: audioEngine.deckB))
    }
    
    var body: some View {
        ZStack {
            Color(white: 0.12).ignoresSafeArea()
            
            VStack(spacing: 0) {
                // Top toolbar
                HStack(spacing: 8) {
                    Text("FreeDJ")
                        .font(.system(size: 14, weight: .bold, design: .rounded))
                        .foregroundStyle(.white)
                    Spacer()
                    Button("Settings") { showSettings = true }
                        .font(.system(size: 11))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(Color.gray.opacity(0.3))
                        .cornerRadius(4)
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 6)
                .background(Color(white: 0.08))
                
                // Landscape layout: waveforms side by side
                HStack(spacing: 8) {
                    // Left deck
                    VStack(spacing: 2) {
                        waveformPanel(deck: audioEngine.deckA, data: waveformA, color: colorA,
                                      showBrowser: $showBrowserA)
                            .frame(height: 100)
                        
                        ChannelStripView(deck: audioEngine.deckA, accentColor: colorA, mirrored: false)
                            .frame(maxWidth: .infinity)
                    }
                    
                    // Master section
                    VStack(spacing: 8) {
                        MasterSectionView(audioEngine: audioEngine)
                            .frame(width: 70)
                        
                        // Crossfader
                        CrossfaderView(value: Binding(get: { audioEngine.crossfader }, 
                                                       set: { audioEngine.crossfader = $0 }))
                            .frame(height: 60)
                    }
                    
                    // Right deck
                    VStack(spacing: 2) {
                        waveformPanel(deck: audioEngine.deckB, data: waveformB, color: colorB,
                                      showBrowser: $showBrowserB)
                            .frame(height: 100)
                        
                        ChannelStripView(deck: audioEngine.deckB, accentColor: colorB, mirrored: true)
                            .frame(maxWidth: .infinity)
                    }
                }
                .padding(6)
            }
        }
        .ignoresSafeArea()
        .preferredColorScheme(.dark)
        .sheet(isPresented: $showBrowserA) {
            FileBrowserView(deck: audioEngine.deckA, libraryIndex: libraryIndex, midiState: fileBrowserState)
        }
        .sheet(isPresented: $showBrowserB) {
            FileBrowserView(deck: audioEngine.deckB, libraryIndex: libraryIndex, midiState: fileBrowserState)
        }
        .sheet(isPresented: $showSettings) {
            SettingsView(controlMapper: controlMapper, midiManager: midiManager, libraryIndex: libraryIndex)
        }
        .onAppear {
            // Wire MIDI
            midiManager.onCC = { [weak controlMapper, weak audioEngine] channel, cc, value in
                guard let mapper = controlMapper, let engine = audioEngine else { return }
                var crossfader = engine.crossfader
                mapper.handleCC(cc: cc, midiChannel: channel, value: value,
                               deckA: engine.deckA, deckB: engine.deckB,
                               crossfader: &crossfader,
                               onFileBrowserBack: { },
                               openBrowserA: { self.showBrowserA = true },
                               openBrowserB: { self.showBrowserB = true },
                               fileBrowserScroll: { direction in self.fileBrowserState.scroll(direction: direction) },
                               fileBrowserSelect: { self.fileBrowserState.select() })
                engine.crossfader = crossfader
            }
        }
    }
    
    @ViewBuilder
    private func waveformPanel(deck: DeckController, data: WaveformData, color: Color,
                              showBrowser: Binding<Bool>) -> some View {
        WaveformView(data: data, deck: deck, accentColor: color)
            .overlay(alignment: .topTrailing) {
                Button(action: { showBrowser.wrappedValue = true }) {
                    Image(systemName: "folder.badge.plus")
                        .font(.caption)
                        .foregroundStyle(color)
                        .padding(4)
                        .background(Color(white: 0.08))
                        .cornerRadius(4)
                }
                .padding(4)
            }
    }
}

#endif
