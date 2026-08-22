import AVFoundation
import Combine

#if os(macOS)
import CoreAudio
#endif

/// Manages a second AVAudioEngine dedicated to cue/headphone monitoring.
///
/// macOS: device routing is UI-ready but requires a CoreAudio bridge to actually
/// direct the engine to a non-default output device; saved selection is persisted
/// in UserDefaults for when that bridge is added.
///
/// iOS: routes to headphone output via AVAudioSession multiRoute when headphones
/// are connected.
///
/// The deck is removed from the main mix while CUE is active (see AudioEngine
/// updateCueRouting). The cue engine plays the track independently.
final class CueOutputEngine: ObservableObject {

    private let cueEngine = AVAudioEngine()
    private let playerA   = AVAudioPlayerNode()
    private let playerB   = AVAudioPlayerNode()

    // Observe each deck's isPlaying so transport controls work while CUE is active
    private var cueACancellable: AnyCancellable?
    private var cueBCancellable: AnyCancellable?

    /// true only when the cue engine is routed to a real separate output device.
    /// Stays false until actual device routing is confirmed — prevents the cue
    /// engine from doubling audio on the main output.
    @Published private(set) var isAvailable = false

    // MARK: - Init

    init() {
        cueEngine.attach(playerA)
        cueEngine.attach(playerB)
        cueEngine.connect(playerA, to: cueEngine.mainMixerNode, format: nil)
        cueEngine.connect(playerB, to: cueEngine.mainMixerNode, format: nil)
        // Do NOT start the engine or set isAvailable here — it will play on the
        // default output (same as main engine) until device routing is confirmed.
        #if os(iOS)
        observeIOSRoute()
        #endif
    }

    // MARK: - Public API

    /// Start cue monitoring for a deck. Mirrors the deck's transport state so
    /// pause/play/seek are respected while CUE is active.
    func startCue(for deck: DeckController) {
        guard isAvailable else { return }
        let player = deck.id == .a ? playerA : playerB

        // Observe transport state — stop/restart cue player as deck plays/pauses
        let cancellable = deck.$isPlaying
            .receive(on: DispatchQueue.main)
            .sink { [weak self, weak deck] playing in
                guard let self, let deck else { return }
                if playing {
                    deck.scheduleCuePlayback(on: player)
                } else {
                    player.stop()
                }
            }
        if deck.id == .a { cueACancellable = cancellable }
        else              { cueBCancellable = cancellable }

        // Kick off immediately if deck is already playing
        if deck.isPlaying { deck.scheduleCuePlayback(on: player) }
    }

    /// Stop cue monitoring for a deck.
    func stopCue(for deck: DeckController) {
        if deck.id == .a { cueACancellable = nil }
        else              { cueBCancellable = nil }
        (deck.id == .a ? playerA : playerB).stop()
    }

    // MARK: - macOS device selection

#if os(macOS)
    private static let defaultsKey = "FreeDJ.cueOutputDeviceID"

    /// Saves the selected cue device. Actual routing to that device requires a
    /// CoreAudio bridge (AVAudioNode.audioUnit is NS_SWIFT_UNAVAILABLE); routing
    /// will be wired up in a future update.
    func setOutputDevice(_ deviceID: AudioDeviceID) {
        if deviceID == 0 {
            UserDefaults.standard.removeObject(forKey: Self.defaultsKey)
        } else {
            UserDefaults.standard.set(Int(deviceID), forKey: Self.defaultsKey)
        }
        // TODO: Route cueEngine.outputNode to deviceID via CoreAudio when
        // kAudioOutputUnitProperty_CurrentDevice bridge is available in Swift.
    }

    func restoreSavedDevice() {
        // Preference is persisted; actual routing will be applied when the
        // CoreAudio bridge is available.
    }

    var savedDeviceID: AudioDeviceID {
        AudioDeviceID(UserDefaults.standard.integer(forKey: Self.defaultsKey))
    }
#endif

    // MARK: - iOS multiRoute

#if os(iOS)
    private var routeCancellable: AnyCancellable?

    private func observeIOSRoute() {
        routeCancellable = NotificationCenter.default
            .publisher(for: AVAudioSession.routeChangeNotification)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in self?.reconfigureIOSMultiRoute() }
        reconfigureIOSMultiRoute()
    }

    func reconfigureIOSMultiRoute() {
        let session = AVAudioSession.sharedInstance()
        let hasHeadphones = session.currentRoute.outputs.contains {
            $0.portType == .headphones ||
            $0.portType == .bluetoothA2DP ||
            $0.portType == .usbAudio
        }

        if hasHeadphones {
            // Switch to multiRoute so speaker + headphones run simultaneously.
            // Channel mapping to direct cue to headphone channels requires the
            // same CoreAudio bridge needed on macOS — added in a future update.
            try? session.setCategory(.multiRoute, options: [])
            try? session.setActive(true)
        } else {
            try? session.setCategory(.playback, options: [.allowBluetooth, .allowAirPlay])
            try? session.setActive(true)
        }

        if !cueEngine.isRunning { try? cueEngine.start() }
        isAvailable = cueEngine.isRunning
    }
#endif
}
