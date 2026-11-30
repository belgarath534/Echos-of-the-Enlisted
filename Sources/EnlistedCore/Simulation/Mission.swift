/// Scenery placed in a mission. Purely visual for now (no collision),
/// except that the map has hard edges.
public struct Prop: Sendable, Hashable {
    public enum Kind: String, Sendable {
        case farmhouse, barn, haystack, fence, tree, road, cart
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

/// Static layout and text for one playable mission.
public struct Mission: Sendable {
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
    public let musicTrack: String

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
        musicTrack: "dark_times")
}
