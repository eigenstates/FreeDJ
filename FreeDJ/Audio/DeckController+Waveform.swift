import AVFoundation
import Combine

// MARK: - Playhead update used by WaveformData's 30fps timer
extension DeckController {
    /// Updates currentPosition from AVAudioPlayerNode's render timeline.
    func updateCurrentPosition() {
        guard isPlaying,
              let nodeTime   = playerNode.lastRenderTime,
              let playerTime = playerNode.playerTime(forNodeTime: nodeTime),
              sampleRate > 0 else { return }
        let playedFrames = pausedPosition + playerTime.sampleTime
        currentPosition = Double(playedFrames) / sampleRate
    }
}
