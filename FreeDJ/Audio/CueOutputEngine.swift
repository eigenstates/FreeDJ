import AVFoundation
import Combine
import AudioToolbox

#if os(macOS)
import AppKit   // NSSound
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
        #if os(macOS)
        startCueMac(for: deck)
        // dropFirst() skips the immediate emission of the current value — without it,
        // the sink fires instantly and calls startCueMac a second time, creating an
        // orphaned NSSound (NSSound retains itself during playback) that can't be stopped.
        let cancellable = deck.$isPlaying
            .dropFirst()
            .receive(on: DispatchQueue.main)
            .sink { [weak self, weak deck] playing in
                guard let self, let deck else { return }
                if playing { self.startCueMac(for: deck) }
                else       { self.stopCueMac(for: deck) }
            }
        if deck.id == .a { cueACancellable = cancellable }
        else              { cueBCancellable = cancellable }
        #else
        let player = deck.id == .a ? playerA : playerB
        let cancellable = deck.$isPlaying
            .dropFirst()
            .receive(on: DispatchQueue.main)
            .sink { [weak self, weak deck] playing in
                guard let self, let deck else { return }
                if playing { deck.scheduleCuePlayback(on: player) }
                else       { player.stop() }
            }
        if deck.id == .a { cueACancellable = cancellable }
        else              { cueBCancellable = cancellable }
        if deck.isPlaying { deck.scheduleCuePlayback(on: player) }
        #endif
    }

    /// Stop cue monitoring for a deck.
    func stopCue(for deck: DeckController) {
        if deck.id == .a { cueACancellable = nil }
        else              { cueBCancellable = nil }
        #if os(macOS)
        stopCueMac(for: deck)
        #else
        (deck.id == .a ? playerA : playerB).stop()
        #endif
    }

    // MARK: - macOS device selection (NSSound-based)
    //
    // AVAudioEngine cannot be directed to a non-default CoreAudio device via
    // public API in macOS 26 (AUAudioUnit.audioUnit was removed). NSSound is
    // used instead: it supports all common DJ audio formats and has a
    // deviceIdentifier property for choosing the output device.

#if os(macOS)
    private static let defaultsKey    = "FreeDJ.cueOutputDeviceID"
    private static let deviceUIDKey   = "FreeDJ.cueOutputDeviceUID"

    private var cueSoundA: NSSound?
    private var cueSoundB: NSSound?
    private var cueDeviceUID: String?   // NSSound deviceIdentifier (UID string)

    // Override startCue to use NSSound on macOS
    func startCueMac(for deck: DeckController) {
        guard isAvailable, let url = deck.loadedFileURL else { return }
        // Always stop the existing sound first — NSSound retains itself during
        // playback, so an unreferenced playing sound will continue indefinitely.
        if deck.id == .a { cueSoundA?.stop() } else { cueSoundB?.stop() }
        guard deck.isPlaying else { return }   // don't start cue if deck is paused/stopped
        let sound = NSSound(contentsOf: url, byReference: true)
        sound?.playbackDeviceIdentifier = cueDeviceUID
        sound?.currentTime = deck.currentPosition
        sound?.play()
        if deck.id == .a { cueSoundA = sound } else { cueSoundB = sound }
    }

    func stopCueMac(for deck: DeckController) {
        if deck.id == .a { cueSoundA?.stop(); cueSoundA = nil }
        else              { cueSoundB?.stop(); cueSoundB = nil }
    }

    func setOutputDevice(_ deviceID: AudioDeviceID) {
        if deviceID == 0 {
            isAvailable = false
            cueDeviceUID = nil
            UserDefaults.standard.removeObject(forKey: Self.defaultsKey)
            UserDefaults.standard.removeObject(forKey: Self.deviceUIDKey)
            return
        }

        // Resolve the device UID (a stable string identifier for NSSound)
        var cfUID: CFString? = nil
        var size = UInt32(MemoryLayout<CFString>.size)
        var addr = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyDeviceUID,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain)
        let err = AudioObjectGetPropertyData(deviceID, &addr, 0, nil, &size, &cfUID)
        guard err == noErr, let uid = cfUID as String? else {
            print("CueOutputEngine: could not read device UID for device \(deviceID)")
            return
        }

        cueDeviceUID = uid
        isAvailable  = true
        UserDefaults.standard.set(Int(deviceID), forKey: Self.defaultsKey)
        UserDefaults.standard.set(uid,           forKey: Self.deviceUIDKey)
    }

    func restoreSavedDevice() {
        let saved = AudioDeviceID(UserDefaults.standard.integer(forKey: Self.defaultsKey))
        guard saved != 0,
              AudioDeviceManager.shared.devices.contains(where: { $0.id == saved }) else { return }
        setOutputDevice(saved)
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
