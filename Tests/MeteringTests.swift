import AVFoundation
import Foundation

@main
enum MeteringTests {
    static func near(_ actual: Float, _ expected: Float, tolerance: Float = 0.0001) {
        precondition(abs(actual - expected) < tolerance, "Expected \(expected), got \(actual)")
    }

    static func buffer(peak: Float, format: AVAudioFormat, frames: AVAudioFrameCount = 4096) -> AVAudioPCMBuffer {
        let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frames)!
        buffer.frameLength = frames
        for channel in 0..<Int(format.channelCount) {
            for frame in 0..<Int(frames) {
                buffer.floatChannelData![channel][frame] = channel == 0 ? 0 : -peak
            }
        }
        return buffer
    }

    static func renderChannel(volume: Float? = nil, crossfade: Float, master: Float,
                              gainDB: Float = 0, eqLow: Float = 0) throws -> (Float, Float) {
        let engine = AVAudioEngine()
        let deck = DeckController(id: .a)
        let format = AVAudioFormat(standardFormatWithSampleRate: 44100, channels: 2)!
        for node in deck.nodes { engine.attach(node) }
        AudioEngine.connectChain(deck, in: engine, to: engine.mainMixerNode, format: format)
        if let volume { deck.volume = volume }
        deck.eqLow = eqLow
        deck.eqNode.globalGain = gainDB
        if gainDB != 0 { deck.eqNode.bypass = false }
        deck.mixerNode.outputVolume = crossfade
        engine.mainMixerNode.outputVolume = master
        let meter = AudioPeakMeter()
        let outputMeter = AudioPeakMeter()
        let renderedMeter = AudioPeakMeter()
        deck.faderNode.installTap(onBus: 0, bufferSize: 1024, format: format) { buffer, _ in
            meter.store(buffer)
        }
        engine.mainMixerNode.installTap(onBus: 0, bufferSize: 1024, format: format) { buffer, _ in
            outputMeter.store(buffer)
        }
        try engine.enableManualRenderingMode(.offline, format: format, maximumFrameCount: 1024)
        try engine.start()
        defer { engine.stop() }
        deck.playerNode.scheduleBuffer(buffer(peak: 0.8, format: format), at: nil, options: .loops)
        deck.playerNode.play()
        let output = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 1024)!
        for _ in 0..<100 {
            let status = try engine.renderOffline(1024, to: output)
            precondition(status == .success)
            renderedMeter.store(output)
        }
        let outputLevel = outputMeter.readLevel(elapsed: 1.0 / 30)
        near(outputLevel, renderedMeter.readLevel(elapsed: 1.0 / 30), tolerance: 0.001)
        return (meter.readLevel(elapsed: 1.0 / 30), outputLevel)
    }

    static func main() throws {
        precondition(!LowPowerMode.effective(manual: false, system: false))
        precondition(LowPowerMode.effective(manual: true, system: false))
        precondition(LowPowerMode.effective(manual: false, system: true))
        precondition(LowPowerMode.effective(manual: true, system: true))

        let deck = DeckController(id: .a)
        precondition(deck.timePitchNode.bypass && deck.eqNode.bypass)
        deck.tempo = 5
        precondition(!deck.timePitchNode.bypass)
        deck.tempo = 0
        precondition(deck.timePitchNode.bypass)
        deck.eqLow = 3
        deck.eqHigh = -2
        precondition(!deck.eqNode.bypass)
        deck.eqLow = 0
        precondition(!deck.eqNode.bypass)
        deck.eqHigh = 0
        precondition(deck.eqNode.bypass)

        near(AudioPeakMeter.level(forPeak: 0), 0)
        near(AudioPeakMeter.level(forPeak: pow(10, -48.0 / 20)), 0)
        near(AudioPeakMeter.level(forPeak: pow(10, -6.0 / 20)), AudioPeakMeter.cautionLevel)
        near(AudioPeakMeter.level(forPeak: 1), AudioPeakMeter.clippingLevel)
        precondition(AudioPeakMeter.level(forPeak: 0.999) < AudioPeakMeter.clippingLevel)
        precondition(AudioPeakMeter.level(forPeak: 1.01) > AudioPeakMeter.clippingLevel)

        func position(db: Float) -> Float {
            AudioPeakMeter.displayPosition(forLevel: AudioPeakMeter.level(forPeak: pow(10, db / 20)))
        }
        near(position(db: -48), 0)
        near(position(db: -24), 0.15)
        near(position(db: -6), AudioPeakMeter.cautionLevel)
        near(position(db: 0), AudioPeakMeter.clippingLevel)
        near(position(db: 6), 1)
        precondition(position(db: -24.001) < position(db: -24))
        precondition(position(db: -23.999) > position(db: -24))
        near(position(db: -24.001), position(db: -23.999))

        let format = AVAudioFormat(standardFormatWithSampleRate: 44100, channels: 2)!
        let meter = AudioPeakMeter()
        meter.store(buffer(peak: 1.1, format: format))
        meter.store(buffer(peak: 0.1, format: format))
        precondition(meter.readLevel(elapsed: 1.0 / 30) > AudioPeakMeter.clippingLevel,
                     "A later quiet buffer must not erase a transient overload")
        precondition(meter.readLevel(elapsed: 0.2) >= AudioPeakMeter.clippingLevel)
        precondition(meter.readLevel(elapsed: 0.2) >= AudioPeakMeter.clippingLevel)
        precondition(meter.readLevel(elapsed: 0.2) < AudioPeakMeter.clippingLevel)
        near(meter.readLevel(elapsed: 10), 0)
        near(meter.readLevel(elapsed: 1), 0)
        meter.store(buffer(peak: 1.1, format: format))
        _ = meter.readLevel(elapsed: 0.1)
        meter.reset()
        near(meter.readLevel(elapsed: 0.1), 0)

        let initial = try renderChannel(crossfade: 1, master: 1)
        near(initial.0, AudioPeakMeter.level(forPeak: 0.64), tolerance: 0.001)
        let normal = try renderChannel(volume: 0.5, crossfade: 1, master: 1)
        near(normal.0, AudioPeakMeter.level(forPeak: 0.4), tolerance: 0.001)
        near(normal.1, normal.0, tolerance: 0.001)
        let quarterFader = try renderChannel(volume: 0.25, crossfade: 1, master: 1)
        near(quarterFader.0, AudioPeakMeter.level(forPeak: 0.2), tolerance: 0.001)
        let lowFaderTravel = (AudioPeakMeter.displayPosition(forLevel: normal.0)
                             - AudioPeakMeter.displayPosition(forLevel: quarterFader.0)) * 49
        precondition(lowFaderTravel >= 9, "Lower-half fader movement needs at least 9 pixels of compact meter travel")
        let attenuated = try renderChannel(volume: 0.5, crossfade: 0.25, master: 0.25)
        near(attenuated.0, normal.0, tolerance: 0.001)
        near(attenuated.1, AudioPeakMeter.level(forPeak: 0.025), tolerance: 0.001)
        let muted = try renderChannel(volume: 0.5, crossfade: 0, master: 1)
        near(muted.0, normal.0, tolerance: 0.001)
        near(muted.1, 0)
        let faderDown = try renderChannel(volume: 0, crossfade: 1, master: 1)
        near(faderDown.0, 0)
        near(faderDown.1, 0)
        let boosted = try renderChannel(volume: 1, crossfade: 1, master: 1, gainDB: 6)
        precondition(boosted.0 > AudioPeakMeter.clippingLevel,
                     "EQ boosts must be measured and indicate overload")
        let adjustedEQ = try renderChannel(volume: 1, crossfade: 1, master: 1, eqLow: 6)
        precondition(adjustedEQ.0 > AudioPeakMeter.clippingLevel,
                     "An adjusted EQ must process audio after being bypassed")
        print("PASS: expanded low-level display, fixed dBFS thresholds, transient capture, decay, and offline channel/output metering")
    }
}
