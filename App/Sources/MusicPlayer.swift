import AVFoundation
import Observation

/// Background music. Uses the `.playback` audio session so the game is
/// audible even with the silent switch on, which matters for players who
/// play by ear. VoiceOver speech still plays over it.
@MainActor @Observable
final class MusicPlayer {
    private var player: AVAudioPlayer?
    private(set) var currentTrack: String?

    var isMuted = false {
        didSet { player?.volume = isMuted ? 0 : volume }
    }

    var volume: Float = 0.6 {
        didSet { if !isMuted { player?.volume = volume } }
    }

    init() {
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .default)
        try? AVAudioSession.sharedInstance().setActive(true)
    }

    func play(_ track: String, volume: Float = 0.6) {
        self.volume = volume
        guard track != currentTrack,
              let url = Bundle.main.url(forResource: track, withExtension: "mp3") else { return }
        player?.stop()
        player = try? AVAudioPlayer(contentsOf: url)
        player?.numberOfLoops = -1
        player?.volume = isMuted ? 0 : volume
        player?.play()
        currentTrack = track
    }

    func stop() {
        player?.stop()
        currentTrack = nil
    }
}
