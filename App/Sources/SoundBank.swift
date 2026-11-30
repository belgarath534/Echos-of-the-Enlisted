import AVFoundation
import RealityKit

/// Loads and caches RealityKit audio. Spatial sounds are played from an
/// entity in the world, so they come from the right direction and distance
/// in headphones. Missing files are skipped silently.
@MainActor
final class SoundBank {
    private var cache: [String: AudioFileResource] = [:]

    func resource(_ name: String, mode: AudioResource.InputMode, loop: Bool = false) -> AudioFileResource? {
        let key = "\(name)|\(mode)|\(loop)"
        if let r = cache[key] { return r }
        guard Bundle.main.url(forResource: name, withExtension: "m4a") != nil,
              let r = try? AudioFileResource.load(
                named: name + ".m4a", in: nil, inputMode: mode,
                loadingStrategy: .preload, shouldLoop: loop)
        else { return nil }
        cache[key] = r
        return r
    }

    @discardableResult
    func play(_ name: String, on entity: Entity, mode: AudioResource.InputMode = .spatial,
              gain: Double = 0, loop: Bool = false) -> AudioPlaybackController? {
        guard let r = resource(name, mode: mode, loop: loop) else { return nil }
        let controller = entity.playAudio(r)
        controller.gain = gain
        return controller
    }
}

/// Short menu sounds outside the 3D world.
@MainActor
enum UISounds {
    private static var players: [String: AVAudioPlayer] = [:]

    static func play(_ name: String, volume: Float = 0.8) {
        if players[name] == nil, let url = Bundle.main.url(forResource: name, withExtension: "m4a") {
            players[name] = try? AVAudioPlayer(contentsOf: url)
        }
        guard let p = players[name] else { return }
        p.volume = volume
        p.currentTime = 0
        p.play()
    }
}
