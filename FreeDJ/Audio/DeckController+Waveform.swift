import AVFoundation
import Combine

// MARK: - Public buffer accessor used by WaveformData
extension DeckController {
    /// Exposes the loaded PCM buffer for waveform rendering.
    var currentBuffer: AVAudioPCMBuffer? { audioBuffer }

    /// Exposes current playback position for the 30fps timer.
    func updateCurrentPosition() {
        guard isPlaying,
              let nodeTime   = playerNode.lastRenderTime,
              let playerTime = playerNode.playerTime(forNodeTime: nodeTime),
              sampleRate > 0 else { return }
        let playedFrames = pausedPosition + playerTime.sampleTime
        currentPosition = Double(playedFrames) / sampleRate
    }
}
