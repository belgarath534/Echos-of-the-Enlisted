/// Static stats for a firearm. Numbers are first-pass gameplay values,
/// loosely based on the real weapons, and expected to be tuned.
public struct Weapon: Hashable, Sendable {
    public let id: String
    public let name: String
    public let magazineSize: Int
    public let startingReserve: Int
    /// Seconds between shots.
    public let fireInterval: Double
    public let damage: Double
    /// Distance in meters at which hit chance has fallen to zero.
    public let maxRange: Double
    /// Hit chance at point-blank range (0...1).
    public let baseAccuracy: Double
    public let reloadTime: Double

    public static let thompsonM1A1 = Weapon(
        id: "thompson_m1a1", name: "M1A1 Thompson", magazineSize: 30, startingReserve: 120,
        fireInterval: 0.09, damage: 22, maxRange: 50, baseAccuracy: 0.55, reloadTime: 2.8)

    public static let mp40 = Weapon(
        id: "mp40", name: "MP 40", magazineSize: 32, startingReserve: 128,
        fireInterval: 0.11, damage: 21, maxRange: 55, baseAccuracy: 0.6, reloadTime: 2.6)

    public static let mosinNagantScoped = Weapon(
        id: "mosin_9130_pu", name: "Mosin-Nagant M91/30 (scoped)", magazineSize: 5, startingReserve: 40,
        fireInterval: 1.6, damage: 100, maxRange: 300, baseAccuracy: 0.95, reloadTime: 3.5)

    public static let arisakaType38Carbine = Weapon(
        id: "arisaka_type38_carbine", name: "Type 38 Arisaka Carbine", magazineSize: 5, startingReserve: 50,
        fireInterval: 1.2, damage: 70, maxRange: 150, baseAccuracy: 0.85, reloadTime: 3.0)

    /// Generic rifle for non-playable soldiers.
    public static let serviceRifle = Weapon(
        id: "service_rifle", name: "Service Rifle", magazineSize: 8, startingReserve: 48,
        fireInterval: 1.0, damage: 45, maxRange: 120, baseAccuracy: 0.5, reloadTime: 2.5)
}

/// Each playable character's special kit from the design document.
public enum Gadget: String, Sendable {
    /// Artie: SCR-300 radio. Calls in a delayed mortar strike.
    case radio
    /// Lukas: Pionier demolition kit. Plants timed charges.
    case demolitionKit
    /// Nadia: flare gun. Marks enemies near the impact point.
    case flareGun
    /// Kenji: field trauma kit. Fast revive of a downed ally.
    case traumaKit

    public var displayName: String {
        switch self {
        case .radio: "SCR-300 Radio"
        case .demolitionKit: "Pionier Demolition Kit"
        case .flareGun: "Flare Gun"
        case .traumaKit: "Field Trauma Kit"
        }
    }

    /// Short button title.
    public var shortName: String {
        switch self {
        case .radio: "Radio"
        case .demolitionKit: "Charge"
        case .flareGun: "Flare"
        case .traumaKit: "Field kit"
        }
    }

    public var usageHint: String {
        switch self {
        case .radio: "Calls a mortar strike on your target."
        case .demolitionKit: "Plants a charge a few steps ahead, or throws it at a close target. It blows after four seconds."
        case .flareGun: "Fires a flare at your target that marks nearby enemies, making them easier to hit."
        case .traumaKit: "Patches you up, restoring health."
        }
    }

    /// Seconds before the gadget can be used again.
    public var cooldown: Double {
        switch self {
        case .radio: 30
        case .demolitionKit: 15
        case .flareGun: 20
        case .traumaKit: 20
        }
    }
}
