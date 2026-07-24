import SwiftUI

#if os(iOS)
/// Full iOS DJ interface with landscape-only layout and touch controls
struct iOSContentView: View {
    let audioEngine: AudioEngine
    @ObservedObject var libraryIndex: AudioLibraryIndex
    let midiManager: MIDIInputManager
    
    @StateObject private var waveformA: WaveformData
    @StateObject private var waveformB: WaveformData
    @StateObject private var beatMatch: BeatMatchController
    @StateObject private var controlMapper = ControlMapper()
    @StateObject private var fileBrowserState = FileBrowserMIDIState()
    
    @State private var showBrowserA = false
    @State private var showBrowserB = false
    @State private var showSettings = false
    
    private let colorA = Color(red: 0.17, green: 0.5, blue: 1.0)
    private let colorB = Color(red: 1.0, green: 0.5, blue: 0.0)
    
    init(audioEngine: AudioEngine, libraryIndex: AudioLibraryIndex, midiManager: MIDIInputManager) {
        self.audioEngine = audioEngine
        self.libraryIndex = libraryIndex
        self.midiManager = midiManager
        _waveformA = StateObject(wrappedValue: WaveformData(deck: audioEngine.deckA))
        _waveformB = StateObject(wrappedValue: WaveformData(deck: audioEngine.deckB))
        _beatMatch = StateObject(wrappedValue: BeatMatchController(deckA: audioEngine.deckA,
                                                                    deckB: audioEngine.deckB))
    }
    
    var body: some View {
        ZStack {
            Color(white: 0.12).ignoresSafeArea()
            
            HStack(spacing: 4) {
                // LEFT DECK
                VStack(spacing: 2) {
                    waveformSection(deck: audioEngine.deckA, data: waveformA, color: colorA,
                                   showBrowser: $showBrowserA)
                    
                    deckControls(deck: audioEngine.deckA, color: colorA)
                }
                
                // MASTER SECTION
                VStack(spacing: 4) {
                    VStack(spacing: 8) {
                        HStack(spacing: 4) {
                            Button(action: { showBrowserA = true }) {
                                Image(systemName: "folder.badge.plus")
                                    .font(.system(size: 11))
                                    .foregroundStyle(colorA)
                                    .padding(6)
                                    .background(Color(white: 0.1))
                                    .cornerRadius(4)
                            }
                            
                            Button(action: { showBrowserB = true }) {
                                Image(systemName: "folder.badge.plus")
                                    .font(.system(size: 11))
                                    .foregroundStyle(colorB)
                                    .padding(6)
                                    .background(Color(white: 0.1))
                                    .cornerRadius(4)
                            }
                            
                            Spacer()
                            
                            Button(action: { showSettings = true }) {
                                Image(systemName: "gear")
                                    .font(.system(size: 11))
                                    .foregroundStyle(.cyan)
                                    .padding(6)
                                    .background(Color(white: 0.1))
                                    .cornerRadius(4)
                            }
                        }
                        .padding(4)
                        .background(Color(white: 0.08))
                        .cornerRadius(4)
                        
                        VStack(spacing: 2) {
                            Text("MASTER")
                                .font(.system(size: 9, weight: .bold))
                                .foregroundStyle(.white)
                            
                            masterVolumeControl()
                            
                            HStack(spacing: 4) {
                                VStack(spacing: 2) {
                                    Text("M").font(.system(size: 8)).foregroundStyle(.gray)
                                    levelMeter(level: audioEngine.outputLevelMaster, height: 40)
                                }
                                
                                VStack(spacing: 2) {
                                    Text("A").font(.system(size: 8)).foregroundStyle(colorA)
                                    levelMeter(level: audioEngine.outputLevelA, height: 40)
                                }
                                
                                VStack(spacing: 2) {
                                    Text("B").font(.system(size: 8)).foregroundStyle(colorB)
                                    levelMeter(level: audioEngine.outputLevelB, height: 40)
                                }
                            }
                        }
                        .padding(4)
                        .background(Color(white: 0.06))
                        .cornerRadius(4)
                    }
                    
                    VStack(spacing: 2) {
                        Text("CROSSFADER")
                            .font(.system(size: 8, weight: .bold))
                            .foregroundStyle(.cyan)
                        
                        crossfaderControl()
                    }
                    .padding(4)
                    .background(Color(white: 0.06))
                    .cornerRadius(4)
                    
                    Spacer()
                }
                .frame(maxWidth: 90)
                
                // RIGHT DECK
                VStack(spacing: 2) {
                    waveformSection(deck: audioEngine.deckB, data: waveformB, color: colorB,
                                   showBrowser: $showBrowserB)
                    
                    deckControls(deck: audioEngine.deckB, color: colorB)
                }
            }
            .padding(4)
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
            wireUpMIDI()
        }
    }
    
    @ViewBuilder
    private func waveformSection(deck: DeckController, data: WaveformData, color: Color,
                                showBrowser: Binding<Bool>) -> some View {
        VStack(spacing: 2) {
            HStack(spacing: 2) {
                Text(deck === audioEngine.deckA ? "DECK A" : "DECK B")
                    .font(.system(size: 9, weight: .bold))
                    .foregroundStyle(color)
                Spacer()
                Text(deck.currentTime.secondsToMMSS())
                    .font(.system(size: 8, design: .monospaced))
                    .foregroundStyle(.gray)
            }
            
            WaveformView(data: data, deck: deck, accentColor: color)
                .frame(height: 60)
                .background(Color(white: 0.05))
                .cornerRadius(4)
            
            HStack(spacing: 2) {
                Button(action: { deck.togglePlayPause() }) {
                    Image(systemName: deck.isPlaying ? "pause.fill" : "play.fill")
                        .font(.system(size: 10))
                        .frame(width: 24, height: 24)
                        .background(deck.isPlaying ? color : Color(white: 0.15))
                        .foregroundStyle(.white)
                        .cornerRadius(3)
                }
                
                Button(action: { deck.toggleCue() }) {
                    Image(systemName: "headphones")
                        .font(.system(size: 10))
                        .frame(width: 24, height: 24)
                        .background(deck.cueing ? color : Color(white: 0.15))
                        .foregroundStyle(.white)
                        .cornerRadius(3)
                }
                
                Button(action: { deck.rewind() }) {
                    Image(systemName: "backward.end.fill")
                        .font(.system(size: 10))
                        .frame(width: 24, height: 24)
                        .background(Color(white: 0.15))
                        .foregroundStyle(.white)
                        .cornerRadius(3)
                }
                
                Spacer()
                
                Button(action: { showBrowser.wrappedValue = true }) {
                    Image(systemName: "folder")
                        .font(.system(size: 10))
                        .frame(width: 24, height: 24)
                        .background(Color(white: 0.15))
                        .foregroundStyle(color)
                        .cornerRadius(3)
                }
            }
        }
    }
    
    @ViewBuilder
    private func deckControls(deck: DeckController, color: Color) -> some View {
        VStack(spacing: 2) {
            // Volume
            VStack(spacing: 1) {
                Text("VOL").font(.system(size: 7, weight: .bold)).foregroundStyle(.gray)
                verticalSlider(value: Binding(get: { deck.volume }, set: { deck.volume = $0 }),
                             range: 0...1, height: 35)
                Text(String(format: "%.0f", deck.volume * 100))
                    .font(.system(size: 7))
                    .foregroundStyle(.cyan)
            }
            
            // Pan
            VStack(spacing: 1) {
                Text("PAN").font(.system(size: 7, weight: .bold)).foregroundStyle(.gray)
                horizontalSlider(value: Binding(get: { deck.pan }, set: { deck.pan = $0 }),
                                range: -1...1, width: 30)
                Text(String(format: "%.1f", deck.pan))
                    .font(.system(size: 7))
                    .foregroundStyle(.cyan)
            }
            
            // EQ: High
            VStack(spacing: 1) {
                Text("HI").font(.system(size: 7, weight: .bold)).foregroundStyle(.gray)
                verticalSlider(value: Binding(get: { (deck.eqHigh + 12) / 24 }, 
                                             set: { deck.eqHigh = ($0 * 24) - 12 }),
                             range: 0...1, height: 25)
                Text(String(format: "%.0f", deck.eqHigh))
                    .font(.system(size: 7))
                    .foregroundStyle(.cyan)
            }
            
            // EQ: Mid
            VStack(spacing: 1) {
                Text("MID").font(.system(size: 7, weight: .bold)).foregroundStyle(.gray)
                verticalSlider(value: Binding(get: { (deck.eqMid + 12) / 24 }, 
                                             set: { deck.eqMid = ($0 * 24) - 12 }),
                             range: 0...1, height: 25)
                Text(String(format: "%.0f", deck.eqMid))
                    .font(.system(size: 7))
                    .foregroundStyle(.cyan)
            }
            
            // EQ: Low
            VStack(spacing: 1) {
                Text("LO").font(.system(size: 7, weight: .bold)).foregroundStyle(.gray)
                verticalSlider(value: Binding(get: { (deck.eqLow + 12) / 24 }, 
                                             set: { deck.eqLow = ($0 * 24) - 12 }),
                             range: 0...1, height: 25)
                Text(String(format: "%.0f", deck.eqLow))
                    .font(.system(size: 7))
                    .foregroundStyle(.cyan)
            }
        }
        .padding(2)
        .background(Color(white: 0.06))
        .cornerRadius(3)
    }
    
    @ViewBuilder
    private func masterVolumeControl() -> some View {
        VStack(spacing: 1) {
            Slider(value: Binding(get: { audioEngine.masterVolume }, 
                                 set: { audioEngine.masterVolume = $0 }),
                  in: 0...1)
                .tint(.cyan)
            
            Text(String(format: "%.0f%%", audioEngine.masterVolume * 100))
                .font(.system(size: 8))
                .foregroundStyle(.cyan)
        }
    }
    
    @ViewBuilder
    private func crossfaderControl() -> some View {
        VStack(spacing: 1) {
            Slider(value: Binding(get: { audioEngine.crossfader }, 
                                 set: { audioEngine.crossfader = $0 }),
                  in: -1...1)
                .tint(.cyan)
            
            HStack {
                Text("A").font(.system(size: 7)).foregroundStyle(colorA)
                Spacer()
                Text(String(format: "%.2f", audioEngine.crossfader))
                    .font(.system(size: 8))
                    .foregroundStyle(.cyan)
                Spacer()
                Text("B").font(.system(size: 7)).foregroundStyle(colorB)
            }
        }
    }
    
    @ViewBuilder
    private func verticalSlider(value: Binding<Double>, range: ClosedRange<Double>, height: CGFloat) -> some View {
        VStack(spacing: 0) {
            Spacer()
            
            // Slider with vertical rotation
            Slider(value: value, in: range)
                .frame(height: height)
                .rotationEffect(.degrees(-90), anchor: .center)
                .offset(y: height / 2)
                .frame(height: 20)
            
            Spacer()
        }
        .frame(height: height + 20)
    }
    
    @ViewBuilder
    private func horizontalSlider(value: Binding<Double>, range: ClosedRange<Double>, width: CGFloat) -> some View {
        Slider(value: value, in: range)
            .frame(width: width)
            .tint(.cyan)
    }
    
    @ViewBuilder
    private func levelMeter(level: Float, height: CGFloat) -> some View {
        VStack(spacing: 0) {
            ZStack(alignment: .bottom) {
                RoundedRectangle(cornerRadius: 2)
                    .fill(Color(white: 0.1))
                
                RoundedRectangle(cornerRadius: 2)
                    .fill(
                        LinearGradient(gradient: Gradient(colors: [
                            Color.green,
                            Color.yellow,
                            Color.red
                        ]), startPoint: .bottom, endPoint: .top)
                    )
                    .frame(height: CGFloat(level) * height)
            }
            .frame(height: height)
        }
    }
    
    private func wireUpMIDI() {
        midiManager.onCC = { [weak self, weak controlMapper, weak audioEngine] channel, cc, value in
            guard let self = self, let mapper = controlMapper, let engine = audioEngine else { return }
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

// MARK: - Helper Extensions
extension TimeInterval {
    func secondsToMMSS() -> String {
        let minutes = Int(self) / 60
        let seconds = Int(self) % 60
        return String(format: "%02d:%02d", minutes, seconds)
    }
}
#endif
