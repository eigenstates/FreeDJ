import AVFoundation
import Combine

/// Wraps AVAudioEngine and owns both DeckControllers plus master/cue buses.
final class AudioEngine: ObservableObject {

    // MARK: - Public deck controllers
    let deckA: DeckController
    let deckB: DeckController

    // MARK: - Private engine
    private let engine = AVAudioEngine()
    private let mainMixer: AVAudioMixerNode
    private let cueMixer = AVAudioMixerNode()

    // MARK: - Master volume (0‑1)
    @Published var masterVolume: Float = 0.8 {
        didSet { mainMixer.outputVolume = masterVolume }
    }

    // MARK: - Crossfader (−1 = A only, 0 = equal, +1 = B only)
    @Published var crossfader: Float = 0.0 {
        didSet { applyCrossfade() }
    }

    // MARK: - Init
    init() {
        mainMixer = engine.mainMixerNode

        deckA = DeckController(id: .a)
        deckB = DeckController(id: .b)

        buildGraph()
        startEngine()
        applyCrossfade()
    }

    // MARK: - Graph construction
    private func buildGraph() {
        let format = engine.mainMixerNode.outputFormat(forBus: 0)

        // Attach all nodes
        for node in deckA.nodes + deckB.nodes + [cueMixer] {
            engine.attach(node)
        }

        // Connect deck A chain
        connectChain(deckA, format: format)
        // Connect deck B chain
        connectChain(deckB, format: format)

        // Cue mixer → output (bus 0 is already main; bus 1 used as headphone proxy)
        engine.connect(cueMixer, to: engine.outputNode, format: format)

        engine.mainMixerNode.outputVolume = masterVolume
    }

    private func connectChain(_ deck: DeckController, format: AVAudioFormat) {
        engine.connect(deck.playerNode,    to: deck.timePitchNode, format: format)
        engine.connect(deck.timePitchNode, to: deck.eqNode,        format: format)
        engine.connect(deck.eqNode,        to: deck.mixerNode,     format: format)
        engine.connect(deck.mixerNode,     to: mainMixer,          format: format)
    }

    /// Re-routes a deck's mixer output to the cue bus when cue is active,
    /// and back to main when deactivated.
    func updateCueRouting(for deck: DeckController) {
        let format = engine.mainMixerNode.outputFormat(forBus: 0)
        engine.disconnectNodeOutput(deck.mixerNode)
        if deck.isCueActive {
            engine.connect(deck.mixerNode, to: cueMixer,   format: format)
        } else {
            engine.connect(deck.mixerNode, to: mainMixer,  format: format)
        }
    }

    // MARK: - Engine start
    private func startEngine() {
#if os(iOS)
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.playback, options: [.allowBluetooth, .allowAirPlay])
        try? session.setActive(true)

        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handleRouteChange(_:)),
            name: AVAudioSession.routeChangeNotification,
            object: nil
        )
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handleInterruption(_:)),
            name: AVAudioSession.interruptionNotification,
            object: nil
        )
#endif
        try? engine.start()
    }

    // MARK: - Crossfade (equal-power)
    private func applyCrossfade() {
        let x = crossfader  // −1…+1
        let gainA = cos(Float((x + 1) / 2) * .pi / 2)
        let gainB = cos(Float((1 - x) / 2) * .pi / 2)
        deckA.mixerNode.outputVolume = gainA
        deckB.mixerNode.outputVolume = gainB
    }

    // MARK: - iOS audio session events
#if os(iOS)
    @objc private func handleRouteChange(_ notification: Notification) {
        // Headphones plugged/unplugged: rebuild cue routing
        updateCueRouting(for: deckA)
        updateCueRouting(for: deckB)
    }

    @objc private func handleInterruption(_ notification: Notification) {
        guard let info = notification.userInfo,
              let typeValue = info[AVAudioSessionInterruptionTypeKey] as? UInt,
              let type = AVAudioSession.InterruptionType(rawValue: typeValue) else { return }
        if type == .began {
            deckA.pause()
            deckB.pause()
        } else {
            try? engine.start()
        }
    }
#endif
}
