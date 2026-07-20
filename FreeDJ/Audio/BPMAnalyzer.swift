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

        // --- 2. Short-time energy per hop (improved: larger window for steady beat) ---
        let hopSize    = Int(sampleRate * 0.023)   // ~23 ms hops (more typical for beat detection)
        let windowSize = Int(sampleRate * 0.093)   // ~93 ms window
        guard hopSize > 0, frameCount > windowSize else { return nil }

        let numHops = (frameCount - windowSize) / hopSize
        guard numHops > 10 else { return nil }
        
        var energy  = [Float](repeating: 0, count: numHops)
        for i in 0..<numHops {
            let start = i * hopSize
            var sum: Float = 0
            for j in start..<(start + windowSize) {
                sum += mono[j] * mono[j]
            }
            energy[i] = sum / Float(windowSize)
        }

        // --- 3. Normalize energy ---
        let maxEnergy = energy.max() ?? 1e-6
        if maxEnergy > 0 {
            for i in 0..<numHops {
                energy[i] = energy[i] / maxEnergy
            }
        }

        // --- 4. Improved onset detection: half-wave rectified difference with pre-emphasis ---
        var onset = [Float](repeating: 0, count: numHops)
        for i in 1..<numHops {
            let diff = energy[i] - energy[i - 1]
            onset[i] = diff > 0 ? diff : 0
        }

        // Apply temporal smoothing to onset (median filter-like effect)
        let smoothedOnset = smoothArray(onset, windowSize: 2)

        // --- 5. Autocorrelation of onset signal ---
        let maxLag   = min(Int(Double(numHops) * 0.5), numHops - 10)
        guard maxLag > 10 else { return nil }
        
        var acf      = [Float](repeating: 0, count: maxLag)
        let onsetMean = smoothedOnset.reduce(0, +) / Float(smoothedOnset.count)
        
        for lag in 0..<maxLag {
            var sum: Float = 0
            var count = 0
            for i in 0..<(numHops - lag) {
                sum += (smoothedOnset[i] - onsetMean) * (smoothedOnset[i + lag] - onsetMean)
                count += 1
            }
            acf[lag] = count > 0 ? sum / Float(count) : 0
        }

        // --- 6. Find dominant peak in BPM range 50–200 (wider range for electronic/hip-hop) ---
        let hopsPerSec = Double(sampleRate) / Double(hopSize)
        let lagForBPM: (Double) -> Int = { bpm in Int(hopsPerSec * 60.0 / bpm) }

        let lagMin = lagForBPM(200)  // shortest period = highest BPM
        let lagMax = lagForBPM(50)   // longest  period = lowest  BPM  (was 60, now 50)
        guard lagMin < lagMax, lagMax < maxLag else { return nil }

        var peakValue: Float = -Float.greatestFiniteMagnitude
        var absoluteLag = lagMin
        for lag in lagMin...min(lagMax, maxLag - 1) {
            if acf[lag] > peakValue {
                peakValue = acf[lag]
                absoluteLag = lag
            }
        }

        // --- 7. Relaxed confidence gate ---
        let maxAcf = acf.max() ?? 0
        let confidence = maxAcf > 0 ? peakValue / maxAcf : 0
        guard confidence > 0.15 else { return nil }  // Balanced threshold (was 0.2, now 0.15)

        // --- 8. Convert lag → BPM ---
        let bpm = hopsPerSec * 60.0 / Double(absoluteLag)
        guard bpm >= 70, bpm <= 200 else { return nil }  // Practical BPM range (80-200 is safe)
        return bpm.rounded()
    }

    /// Smooth an array with a simple moving average
    private static func smoothArray(_ arr: [Float], windowSize: Int) -> [Float] {
        guard windowSize > 0, arr.count > windowSize else { return arr }
        var result = arr
        let w = windowSize / 2
        for i in w..<(arr.count - w) {
            var sum: Float = 0
            for j in (i - w)...(i + w) {
                sum += arr[j]
            }
            result[i] = sum / Float(windowSize + 1)
        }
        return result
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
