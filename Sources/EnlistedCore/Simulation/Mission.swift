/// Scenery placed in a mission. Purely visual (no collision); the map only
/// has hard edges.
public struct Prop: Sendable, Hashable {
    public enum Kind: String, Sendable {
        // Act I: Oakhaven farmland
        case farmhouse, barn, haystack, fence, tree, road, cart
        // Act II: the Foundry rail yard
        case boxcar, foundry, crates, rails, chimney
        // Act III: Sector 9, the Iron Viaduct
        case deck, eastSpan, girder, wreck, sandbags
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
        case farmland, foundry, viaduct
    }

    /// What happens once every enemy and wave is down.
    public enum Finale: Sendable, Equatable {
        /// Mission complete straight away.
        case none
        /// A distant explosion drops the eastern span into the river, then complete.
        case collapse(at: Vector2)
        /// The player must plant a charge within `radius` of the point to finish.
        case plantCharge(at: Vector2, radius: Double, objective: String)
    }

    public var id: String
    public var title: String
    public var location: String
    public var briefing: String
    public var objective: String
    public var completionText: String
    public var character: PlayableCharacter
    public var playerStart: Vector2
    /// Clockwise from north, radians.
    public var playerStartHeading: Double
    public var enemySpawns: [Vector2]
    /// Map is the square from -halfExtent to +halfExtent on both axes.
    public var halfExtent: Double
    public var props: [Prop]
    /// What "walk to objective" and "face objective" point at, e.g. "the farm".
    public var objectiveName: String
    public var objectivePoint: Vector2
    public var musicTrack: String
    public var theme: Theme = .farmland
    public var waves: [Wave] = []
    /// If set, the player can only walk within this distance of the east-west
    /// line through the middle of the map (a bridge deck).
    public var corridorHalfWidth: Double? = nil
    public var openingLine: VoiceLineTrigger = .deploy
    public var finale: Finale = .none

    /// Act I, Artie: clear the enemy outpost at a farm on the Oakhaven
    /// outskirts before the storm hits. The farm is north of the start.
    public static let actOneArtie = Mission(
        id: "act1_artie",
        title: "Act I: The Approach",
        location: "Oakhaven Outskirts",
        briefing: "Foggy farmland and supply roads. An enemy squad has dug in at the Oakhaven farm. Clear them out and secure the outer perimeter before the storm hits.",
        objective: "Clear the enemy outpost at the Oakhaven farm.",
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
        briefing: "An industrial rail yard. Supply lines have collapsed and your platoon has been pushed into the Foundry. Enemy riflemen hold the boxcars between you and the foundry gate. Clear them out, then hold the gate. A counterattack is coming from the east, and an enemy spotter will walk artillery shells onto your position. Keep moving.",
        objective: "Clear the rail yard, then hold the foundry gate.",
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

    /// Act III: Sector 9, the Iron Viaduct. A half-destroyed rail bridge in a
    /// downpour. Hold the middle against attacks from both ends; then the
    /// eastern span goes into the river.
    public static let actThreeArtie = Mission(
        id: "act3_artie",
        title: "Act III: The Convergence",
        location: "Sector 9, the Iron Viaduct",
        briefing: "A massive, half-destroyed rail bridge over the river, in a torrential downpour. It is the last way out of the valley, and every army is converging on it. Hold the middle of the viaduct. They will come from both ends, and the artillery will follow.",
        objective: "Hold the middle of the viaduct.",
        completionText: "HQ never answers. An explosion tears through the eastern span and it drops into the river. You held the bridge, and the platoon is still with you.",
        character: .artie,
        playerStart: Vector2(-90, 0),
        playerStartHeading: .pi / 2,
        enemySpawns: [
            Vector2(-48, 3), Vector2(-30, -3), Vector2(-12, 2),
            Vector2(12, -2), Vector2(30, 3), Vector2(48, -3),
        ],
        halfExtent: 110,
        props: [
            Prop(.deck, at: Vector2(-35, 0), size: Vector2(150, 12)),
            Prop(.eastSpan, at: Vector2(75, 0), size: Vector2(70, 12)),
            Prop(.girder, at: Vector2(0, 6.6), size: Vector2(220, 0.6)),
            Prop(.girder, at: Vector2(0, -6.6), size: Vector2(220, 0.6)),
            Prop(.wreck, at: Vector2(-20, 3), size: Vector2(5, 2.4), rotation: 1.4),
            Prop(.wreck, at: Vector2(26, -3.2), size: Vector2(5, 2.4), rotation: 1.8),
            Prop(.sandbags, at: Vector2(-4, -4), size: Vector2(4, 1)),
            Prop(.sandbags, at: Vector2(6, 4), size: Vector2(4, 1)),
            Prop(.sandbags, at: Vector2(-60, 4), size: Vector2(3, 1)),
            Prop(.sandbags, at: Vector2(62, -4), size: Vector2(3, 1)),
        ],
        objectiveName: "the middle of the viaduct",
        objectivePoint: Vector2(0, 0),
        musicTrack: "volatile_reaction",
        theme: .viaduct,
        waves: [
            Wave(spawns: [Vector2(104, 3), Vector2(100, -3), Vector2(108, 0), Vector2(96, 2)],
                 message: "They are pushing from the east end! Artillery is walking onto the bridge. Keep moving.",
                 startsShelling: true),
            Wave(spawns: [Vector2(-104, -3), Vector2(-100, 3), Vector2(-108, 0), Vector2(-96, -2)],
                 message: "Second assault, from the west end!"),
        ],
        corridorHalfWidth: 5.5,
        openingLine: .sector9,
        finale: .collapse(at: Vector2(75, 0)))

    // MARK: All four soldiers

    /// The mission for `act` (1, 2 or 3) as seen by `character`. Same battle,
    /// different entry point, weapon, gadget and voice.
    public static func act(_ act: Int, as character: PlayableCharacter) -> Mission {
        var m: Mission
        switch act {
        case 1: m = actOneArtie
        case 2: m = actTwoArtie
        default: m = actThreeArtie
        }
        m.character = character
        m.id = "act\(min(max(act, 1), 3))_\(character.id)"

        let entry: (start: Vector2, heading: Double, from: String)
        switch (min(max(act, 1), 3), character.id) {
        case (1, "lukas"): entry = (Vector2(-60, 5), .pi / 2, "You come in from the west.")
        case (1, "nadia"): entry = (Vector2(70, -5), 3 * .pi / 2, "You come in from the east.")
        case (1, "kenji"): entry = (Vector2(-50, -50), .pi / 4, "You come in through the tall grass to the south-west.")
        case (1, _): entry = (actOneArtie.playerStart, actOneArtie.playerStartHeading, "You come up the supply road from the south.")
        case (2, "lukas"): entry = (Vector2(-62, -20), .pi / 2, "You enter the yard from the west.")
        case (2, "nadia"): entry = (Vector2(50, -60), 7 * .pi / 4, "You enter the yard from the south-east.")
        case (2, "kenji"): entry = (Vector2(-50, -60), .pi / 4, "You enter the yard from the south-west.")
        case (2, _): entry = (actTwoArtie.playerStart, actTwoArtie.playerStartHeading, "You enter the yard from the south.")
        case (_, "lukas"): entry = (Vector2(-90, 2), .pi / 2, "You reach the west end of the bridge.")
        case (_, "nadia"): entry = (Vector2(90, 0), 3 * .pi / 2, "You reach the east end of the bridge.")
        case (_, "kenji"): entry = (Vector2(-92, -2), .pi / 2, "You reach the west end of the bridge with your wounded.")
        default: entry = (actThreeArtie.playerStart, actThreeArtie.playerStartHeading, "You reach the west end of the bridge.")
        }
        m.playerStart = entry.start
        m.playerStartHeading = entry.heading
        m.briefing += " " + entry.from + " " + gadgetTip(character)

        if act >= 3 {
            switch character.id {
            case "lukas":
                // The doc's crossover: Lukas is the one who blows the eastern span.
                m.completionText = "The charges go up and the eastern span drops into the river. You got your boys across first."
                m.finale = .plantCharge(
                    at: Vector2(60, 0), radius: 10,
                    objective: "Charges are ready. Walk east to the eastern span and plant a charge there to blow it.")
            case "nadia":
                m.completionText = "The eastern span collapses in the downpour. Cut off from your battalion, you hold the high ground."
            case "kenji":
                m.completionText = "The eastern span falls into the river, but the wounded got across. You held the position."
            default:
                break
            }
        }
        return m
    }

    private static func gadgetTip(_ c: PlayableCharacter) -> String {
        switch c.gadget {
        case .radio:
            return "Your radio calls a mortar strike on your target."
        case .demolitionKit:
            return "Your demolition kit plants a charge that blows a few seconds later. Your own charges will not hurt you."
        case .flareGun:
            return "Your scoped rifle hits hard at long range. Your flare gun marks enemies near where it lands, so they are easier to hit."
        case .traumaKit:
            return "Your field trauma kit patches you up when you are hurt."
        }
    }
}
