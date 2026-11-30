/// Scenery placed in a mission. Purely visual (no collision); the map only
/// has hard edges.
public struct Prop: Sendable, Hashable {
    public enum Kind: String, Sendable {
        // Act I: Oakhaven farmland
        case farmhouse, barn, haystack, fence, tree, road, cart
        // Act II: the Foundry rail yard
        case boxcar, foundry, crates, rails, chimney
    }

    public let kind: Kind
    public let position: Vector2
    /// Width (east-west) and depth (north-south) in meters before rotation.
    public let size: Vector2
    /// Radians, clockwise from north.
    public let rotation: Double

    public init(_ kind: Kind, at position: Vector2, size: Vector2, rotation: Double = 0) {
        self.kind = kind
        self.position = position
        self.size = size
        self.rotation = rotation
    }
}

/// A group of reinforcements that arrives once the current enemies are dead.
/// They already know where the player is.
public struct Wave: Sendable, Hashable {
    public let spawns: [Vector2]
    public let message: String
    /// Enemy artillery starts walking shells toward the player.
    public let startsShelling: Bool

    public init(spawns: [Vector2], message: String, startsShelling: Bool = false) {
        self.spawns = spawns
        self.message = message
        self.startsShelling = startsShelling
    }
}

/// Static layout and text for one playable mission.
public struct Mission: Sendable {
    /// Picks ground, sky, footsteps and music in the app.
    public enum Theme: String, Sendable {
        case farmland, foundry
    }

    public let id: String
    public let title: String
    public let location: String
    public let briefing: String
    public let objective: String
    public let completionText: String
    public let character: PlayableCharacter
    public let playerStart: Vector2
    /// Clockwise from north, radians.
    public let playerStartHeading: Double
    public let enemySpawns: [Vector2]
    /// Map is the square from -halfExtent to +halfExtent on both axes.
    public let halfExtent: Double
    public let props: [Prop]
    /// What "walk to objective" and "face objective" point at, e.g. "the farm".
    public let objectiveName: String
    public let objectivePoint: Vector2
    public let musicTrack: String
    public var theme: Theme = .farmland
    public var waves: [Wave] = []

    /// Act I, Artie: clear the enemy outpost at a farm on the Oakhaven
    /// outskirts before the storm hits. The farm is north of the start.
    public static let actOneArtie = Mission(
        id: "act1_artie",
        title: "Act I: The Approach",
        location: "Oakhaven Outskirts",
        briefing: "Foggy farmland and supply roads. An enemy squad has dug in at the Oakhaven farm, north of your position. Clear them out and secure the outer perimeter before the storm hits.",
        objective: "Clear the enemy outpost at the Oakhaven farm, to the north.",
        completionText: "Perimeter secured. Thunder rolls in from the east. The storm is coming.",
        character: .artie,
        playerStart: Vector2(0, -60),
        playerStartHeading: 0,
        enemySpawns: [
            Vector2(-8, 22), Vector2(6, 25),          // farmhouse yard
            Vector2(-24, 34),                         // behind the barn
            Vector2(18, 8), Vector2(24, 12),          // haystack line
            Vector2(2, 44),                           // back of the farm
        ],
        halfExtent: 80,
        props: [
            Prop(.road, at: Vector2(0, -20), size: Vector2(6, 120)),
            Prop(.farmhouse, at: Vector2(-2, 30), size: Vector2(12, 9)),
            Prop(.barn, at: Vector2(-26, 40), size: Vector2(14, 18), rotation: 0.2),
            Prop(.haystack, at: Vector2(16, 10), size: Vector2(3, 3)),
            Prop(.haystack, at: Vector2(22, 14), size: Vector2(3, 3)),
            Prop(.haystack, at: Vector2(28, 9), size: Vector2(3, 3)),
            Prop(.cart, at: Vector2(5, -5), size: Vector2(2, 4), rotation: 0.6),
            Prop(.fence, at: Vector2(-20, 0), size: Vector2(30, 0.2)),
            Prop(.fence, at: Vector2(25, -2), size: Vector2(30, 0.2)),
            Prop(.tree, at: Vector2(-14, -30), size: Vector2(4, 4)),
            Prop(.tree, at: Vector2(12, -40), size: Vector2(4, 4)),
            Prop(.tree, at: Vector2(-30, 10), size: Vector2(5, 5)),
            Prop(.tree, at: Vector2(34, 30), size: Vector2(5, 5)),
            Prop(.tree, at: Vector2(-40, -45), size: Vector2(5, 5)),
        ],
        objectiveName: "the farm",
        objectivePoint: Vector2(-2, 30),
        musicTrack: "dark_times")

    /// Act II, Artie: the Foundry rail yard. Clear the yard, then hold the
    /// foundry gate against a counterattack from the east while an enemy
    /// spotter walks artillery shells onto your position. Keep moving.
    public static let actTwoArtie = Mission(
        id: "act2_artie",
        title: "Act II: The Siege",
        location: "The Foundry",
        briefing: "An industrial rail yard. Supply lines have collapsed and your platoon has been pushed into the Foundry. Enemy riflemen hold the boxcars between you and the foundry gate, to the north. Clear them out, then hold the gate. A counterattack is coming from the east, and an enemy spotter will walk artillery shells onto your position. Keep moving.",
        objective: "Clear the rail yard, then hold the foundry gate to the north.",
        completionText: "The yard is yours, for now. The survivors are falling back toward the river.",
        character: .artie,
        playerStart: Vector2(0, -65),
        playerStartHeading: 0,
        enemySpawns: [
            Vector2(-16, -14), Vector2(2, -4), Vector2(17, -20),   // among the boxcars
            Vector2(-9, 14), Vector2(13, 24),                      // yard, near the gate
            Vector2(0, 38),                                        // at the gate
        ],
        halfExtent: 80,
        props: [
            Prop(.rails, at: Vector2(-16, 0), size: Vector2(3, 150)),
            Prop(.rails, at: Vector2(0, 0), size: Vector2(3, 150)),
            Prop(.rails, at: Vector2(16, 0), size: Vector2(3, 150)),
            Prop(.boxcar, at: Vector2(-16, -30), size: Vector2(3.2, 13)),
            Prop(.boxcar, at: Vector2(-16, -8), size: Vector2(3.2, 13)),
            Prop(.boxcar, at: Vector2(0, -22), size: Vector2(3.2, 13)),
            Prop(.boxcar, at: Vector2(0, 10), size: Vector2(3.2, 13)),
            Prop(.boxcar, at: Vector2(16, -36), size: Vector2(3.2, 13)),
            Prop(.boxcar, at: Vector2(16, -6), size: Vector2(3.2, 13)),
            Prop(.boxcar, at: Vector2(16, 20), size: Vector2(3.2, 13)),
            Prop(.crates, at: Vector2(-8, -46), size: Vector2(3, 3)),
            Prop(.crates, at: Vector2(8, -50), size: Vector2(3, 3)),
            Prop(.crates, at: Vector2(-27, 14), size: Vector2(3, 3)),
            Prop(.crates, at: Vector2(27, 8), size: Vector2(3, 3)),
            Prop(.foundry, at: Vector2(0, 50), size: Vector2(46, 22)),
            Prop(.chimney, at: Vector2(-20, 52), size: Vector2(4, 4)),
        ],
        objectiveName: "the foundry gate",
        objectivePoint: Vector2(0, 34),
        musicTrack: "industrial_cinematic",
        theme: .foundry,
        waves: [
            Wave(
                spawns: [Vector2(62, 0), Vector2(66, 10), Vector2(60, 18), Vector2(68, -8)],
                message: "Counterattack from the east! Hold the foundry gate. Enemy artillery has your position. Keep moving.",
                startsShelling: true),
        ])
}
