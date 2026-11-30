public typealias SoldierID = Int

public enum LifeState: Equatable, Sendable {
    case active
    /// Down but revivable until `bleedOut` reaches zero.
    case downed(bleedOut: Double)
    case dead
}

/// A soldier in the world: the player, a squadmate, or an enemy.
public struct Soldier: Identifiable, Sendable {
    public let id: SoldierID
    public var name: String
    public var team: Int
    /// Set for the four story characters, nil for regular soldiers.
    public var character: PlayableCharacter?
    public var weapon: Weapon
    public var position: Vector2
    public var health: Double
    public let maxHealth: Double
    public var life: LifeState = .active

    public var roundsInMagazine: Int
    public var reserveRounds: Int
    /// Seconds remaining on a reload; 0 means not reloading.
    public var reloadRemaining: Double = 0
    /// Seconds until the weapon can fire again.
    public var fireCooldown: Double = 0
    /// Seconds until the gadget can be used again.
    public var gadgetCooldown: Double = 0
    /// Seconds remaining that this soldier is marked by a flare.
    public var markedRemaining: Double = 0

    /// Timestamps of recent incoming shots, used for "under heavy fire".
    var recentIncomingShots: [Double] = []
    /// Earliest time this soldier may speak again.
    var nextVoiceLineTime: Double = 0
    /// Enemy AI: has this soldier noticed the player yet?
    public internal(set) var isAware = false
    /// Enemy AI: earliest time this soldier may shoot again.
    var nextAIShotTime: Double = 0

    public init(
        id: SoldierID, name: String, team: Int, weapon: Weapon, position: Vector2,
        character: PlayableCharacter? = nil, maxHealth: Double = 100
    ) {
        self.id = id
        self.name = name
        self.team = team
        self.character = character
        self.weapon = weapon
        self.position = position
        self.maxHealth = maxHealth
        self.health = maxHealth
        self.roundsInMagazine = weapon.magazineSize
        self.reserveRounds = weapon.startingReserve
    }

    public var isActive: Bool { life == .active }
    public var isDowned: Bool { if case .downed = life { true } else { false } }
    public var isReloading: Bool { reloadRemaining > 0 }
    public var isMarked: Bool { markedRemaining > 0 }
    public var gadget: Gadget? { character?.gadget }
}
