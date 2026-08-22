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

    /// true when the cue engine is running and ready to play.
    @Published private(set) var isAvailable = false

    // MARK: - Init

    init() {
        cueEngine.attach(playerA)
        cueEngine.attach(playerB)
        cueEngine.connect(playerA, to: cueEngine.mainMixerNode, format: nil)
        cueEngine.connect(playerB, to: cueEngine.mainMixerNode, format: nil)

        // Start the cue engine immediately on the default output device.
        // On macOS this is the same as the main engine until device selection
        // is wired up. On iOS, multiRoute reconfiguration may restart it.
        try? cueEngine.start()
        isAvailable = cueEngine.isRunning

        #if os(iOS)
        observeIOSRoute()
        #endif
    }

    // MARK: - Public API

    /// Play the deck's current track position on the cue output.
    func startCue(for deck: DeckController) {
        guard isAvailable else { return }
        deck.scheduleCuePlayback(on: deck.id == .a ? playerA : playerB)
    }

    /// Stop cue playback for the given deck.
    func stopCue(for deck: DeckController) {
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
