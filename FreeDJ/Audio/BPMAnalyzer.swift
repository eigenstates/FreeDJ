import AVFoundation
import Accelerate

/// Analyzes an AVAudioPCMBuffer to detect BPM using onset strength + autocorrelation.
/// Returns nil if the signal has insufficient rhythmic content.
enum BPMAnalyzer {

    static func analyze(buffer: AVAudioPCMBuffer) -> Double? {
        guard let channelData = buffer.floatChannelData else { return nil }
        let sampleRate  = buffer.format.sampleRate
        let frameCount  = Int(buffer.frameLength)
        let channelCount = Int(buffer.format.channelCount)

        // --- 1. Mix to mono ---
        var mono = [Float](repeating: 0, count: frameCount)
        for ch in 0..<channelCount {
            let src = channelData[ch]
            for i in 0..<frameCount {
                mono[i] += src[i] / Float(channelCount)
            }
        }

        // --- 2. Short-time energy per hop ---
        let hopSize    = Int(sampleRate * 0.01)   // 10 ms hops
        let windowSize = Int(sampleRate * 0.05)   // 50 ms window
        guard hopSize > 0, frameCount > windowSize else { return nil }

        let numHops = (frameCount - windowSize) / hopSize
        var energy  = [Float](repeating: 0, count: numHops)
        for i in 0..<numHops {
            let start = i * hopSize
            var sum: Float = 0
            for j in start..<(start + windowSize) {
                sum += mono[j] * mono[j]
            }
            energy[i] = sum / Float(windowSize)
        }

        // --- 3. Half-wave rectified first-order difference (onset strength) ---
        var onset = [Float](repeating: 0, count: numHops)
        for i in 1..<numHops {
            onset[i] = max(0, energy[i] - energy[i - 1])
        }

        // --- 4. Autocorrelation of onset signal ---
        let maxLag   = Int(Double(numHops) * 0.5)
        var acf      = [Float](repeating: 0, count: maxLag)
        for lag in 0..<maxLag {
            var sum: Float = 0
            for i in 0..<(numHops - lag) {
                sum += onset[i] * onset[i + lag]
            }
            acf[lag] = sum
        }

        // --- 5. Find dominant peak in BPM range 60–200 ---
        //   Convert BPM range to lag range in hops:
        //   period_hops = (sampleRate / hopSize) * (60 / BPM)
        let hopsPerSec = Double(sampleRate) / Double(hopSize)
        let lagForBPM: (Double) -> Int = { bpm in Int(hopsPerSec * 60.0 / bpm) }

        let lagMin = lagForBPM(200)  // shortest period = highest BPM
        let lagMax = lagForBPM(60)   // longest  period = lowest  BPM
        guard lagMin < lagMax, lagMax < maxLag else { return nil }

        var peakValue: Float = -Float.greatestFiniteMagnitude
        var absoluteLag = lagMin
        for lag in lagMin...lagMax {
            if acf[lag] > peakValue {
                peakValue = acf[lag]
                absoluteLag = lag
            }
        }

        // --- 6. Confidence gate ---
        let maxAcf = acf.max() ?? 0
        let confidence = maxAcf > 0 ? peakValue / maxAcf : 0
        guard confidence > 0.2 else { return nil }

        // --- 7. Convert lag → BPM ---
        let bpm = hopsPerSec * 60.0 / Double(absoluteLag)
        return bpm.rounded()
    }

    /// Returns beat timestamp fractions (0…1) relative to total duration,
    /// used by WaveformData to draw beat markers.
    static func beatTimestamps(buffer: AVAudioPCMBuffer, bpm: Double) -> [Double] {
        let sampleRate = buffer.format.sampleRate
        let duration   = Double(buffer.frameLength) / sampleRate
        let beatPeriod = 60.0 / bpm
        var timestamps: [Double] = []
        var t = 0.0
        while t < duration {
            timestamps.append(t / duration)
            t += beatPeriod
        }
        return timestamps
    }
}

// Helper to allow pointer arithmetic on Array slice
private func +(lhs: [Float].SubSequence, rhs: [Any]) -> [Float] { Array(lhs) }
