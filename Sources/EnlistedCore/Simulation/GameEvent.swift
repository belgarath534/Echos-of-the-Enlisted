/// Everything that happens in the world is reported as an event.
///
/// The app layer drains these each frame: the audio engine plays a spatial
/// sound at `position`, the renderer shows an effect, haptics fire, and the
/// accessibility layer can announce important ones. Keeping events in the
/// core means the game is playable by ear by design, not as an afterthought.
public enum GameEvent: Equatable, Sendable {
    case shotFired(shooter: SoldierID, weaponID: String, from: Vector2)
    case hit(target: SoldierID, by: SoldierID, damage: Double, at: Vector2)
    case missed(target: SoldierID, by: SoldierID, at: Vector2)
    case downed(SoldierID, at: Vector2)
    case killed(SoldierID, at: Vector2)
    case revived(SoldierID, by: SoldierID, at: Vector2)
    case reloadStarted(SoldierID, at: Vector2)
    case reloadFinished(SoldierID)
    /// Field trauma kit used; amount is 0 if already at full health.
    case healed(SoldierID, amount: Double)
    case outOfAmmo(SoldierID)
    case voiceLine(SoldierID, VoiceLine, at: Vector2)
    /// Mortar shell on the way: the whistle should start now.
    case mortarIncoming(target: Vector2, secondsUntilImpact: Double)
    /// Enemy artillery shell on the way (the player's own radio uses mortarIncoming).
    case shellIncoming(target: Vector2, secondsUntilImpact: Double)
    /// A reinforcement wave appeared.
    case enemySpawned(SoldierID, at: Vector2)
    case chargePlanted(by: SoldierID, at: Vector2, fuse: Double)
    case explosion(at: Vector2, radius: Double)
    case flareLaunched(by: SoldierID, at: Vector2)
    case enemyMarked(SoldierID, at: Vector2)
    case structureDestroyed(name: String, at: Vector2)
    /// The player walked into the edge of the map.
    case blocked(SoldierID, at: Vector2)
    /// An enemy noticed the player.
    case enemyAlerted(SoldierID, at: Vector2)
    case objectiveUpdated(String)
    case missionComplete(String)
    case missionFailed(String)

    /// World position for spatial audio, if the event has one.
    public var position: Vector2? {
        switch self {
        case let .shotFired(_, _, p), let .hit(_, _, _, p), let .missed(_, _, p),
            let .downed(_, p), let .killed(_, p), let .revived(_, _, p),
            let .reloadStarted(_, p), let .voiceLine(_, _, p),
            let .mortarIncoming(p, _), let .shellIncoming(p, _), let .enemySpawned(_, p),
            let .chargePlanted(_, p, _),
            let .explosion(p, _), let .flareLaunched(_, p), let .enemyMarked(_, p),
            let .structureDestroyed(_, p), let .blocked(_, p), let .enemyAlerted(_, p):
            return p
        case .reloadFinished, .healed, .outOfAmmo, .objectiveUpdated, .missionComplete, .missionFailed:
            return nil
        }
    }
}
