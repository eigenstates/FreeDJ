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

        // --- 2. Compute RMS energy in short windows ---
        let hopSize    = Int(sampleRate * 0.032)   // ~32 ms for steady beat detection
        let windowSize = Int(sampleRate * 0.064)   // ~64 ms window
        guard hopSize > 0, windowSize > 0, frameCount > windowSize else { return nil }

        let numHops = (frameCount - windowSize) / hopSize
        guard numHops > 20 else { return nil }
        
        var energy  = [Float](repeating: 0, count: numHops)
        for i in 0..<numHops {
            let start = i * hopSize
            let end = min(start + windowSize, frameCount)
            var sum: Float = 0
            for j in start..<end {
                sum += mono[j] * mono[j]
            }
            energy[i] = sqrt(sum / Float(end - start))
        }

        // --- 3. Find local maxima (onset detection) ---
        var onsets = [Float](repeating: 0, count: numHops)
        let threshold = energy.reduce(0, +) / Float(numHops) * 0.5  // energy mean * 0.5
        for i in 1..<(numHops - 1) {
            if energy[i] > energy[i - 1] && energy[i] > energy[i + 1] && energy[i] > threshold {
                onsets[i] = energy[i] - threshold
            }
        }

        // --- 4. Simple autocorrelation on onset times ---
        let maxLag = min(numHops / 2, Int(sampleRate / Double(hopSize) * 2.0))  // up to ~2 sec
        guard maxLag > 10 else { return nil }
        
        var acf = [Float](repeating: 0, count: maxLag)
        for lag in 1..<maxLag {
            var sum: Float = 0
            var count = 0
            for i in 0..<(numHops - lag) {
                sum += onsets[i] * onsets[i + lag]
                count += 1
            }
            acf[lag] = count > 0 ? sum / Float(count) : 0
        }

        // --- 5. Find dominant peak in BPM range 60–200 ---
        let hopsPerSec = Double(sampleRate) / Double(hopSize)
        let lagForBPM: (Double) -> Int = { bpm in Int(hopsPerSec * 60.0 / bpm) }

        let lagMin = lagForBPM(200)
        let lagMax = lagForBPM(60)
        guard lagMin > 0, lagMin < lagMax, lagMax < maxLag else { return nil }

        var peakValue: Float = 0
        var bestLag = lagMin
        
        // Find peak with smoothing (check local neighborhood)
        for lag in lagMin...min(lagMax, maxLag - 1) {
            let smoothed = (acf[max(lag - 1, 0)] + acf[lag] + acf[min(lag + 1, maxLag - 1)]) / 3.0
            if smoothed > peakValue {
                peakValue = smoothed
                bestLag = lag
            }
        }

        // --- 6. Convert lag → BPM with less strict requirements ---
        let bpm = hopsPerSec * 60.0 / Double(bestLag)
        
        // Accept if in valid BPM range (much more permissive)
        guard bpm >= 60, bpm <= 200 else { return nil }
        
        print("[BPM] Detected: \(Int(bpm)) BPM (peak value: \(peakValue), lag: \(bestLag))")
        return bpm.rounded()
    }

    /// Returns beat timestamp fractions (0…1) relative to total duration,
    /// used by WaveformData to draw beat markers.
    /// Marks only downbeats (every 4 beats in 4/4 time) for cleaner visual.
    static func beatTimestamps(buffer: AVAudioPCMBuffer, bpm: Double) -> [Double] {
        let sampleRate = buffer.format.sampleRate
        let duration   = Double(buffer.frameLength) / sampleRate
        let beatPeriod = 60.0 / bpm
        let measurePeriod = beatPeriod * 4.0  // 4/4 time: 4 beats per measure
        var timestamps: [Double] = []
        var t = 0.0
        while t < duration {
            timestamps.append(t / duration)
            t += measurePeriod
        }
        return timestamps
    }
}

// Helper to allow pointer arithmetic on Array slice
private func +(lhs: [Float].SubSequence, rhs: [Any]) -> [Float] { Array(lhs) }
