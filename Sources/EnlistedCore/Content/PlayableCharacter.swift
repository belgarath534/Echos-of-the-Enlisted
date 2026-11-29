/// When a voice line plays.
public enum VoiceLineTrigger: String, CaseIterable, Sendable {
    case deploy
    case underHeavyFire
    case lowAmmo
    case sector9
}

/// A single spoken line. `key` is the localization key used by the String
/// Catalog in the app (English text here is the source/fallback). Native
/// German, Russian and Japanese lines and their audio files hang off the key.
public struct VoiceLine: Hashable, Sendable {
    public let key: String
    public let trigger: VoiceLineTrigger
    public let english: String
}

/// One of the four soldiers from the design document.
public struct PlayableCharacter: Hashable, Sendable, Identifiable {
    public let id: String
    public let rank: String
    public let name: String
    public let age: Int
    public let role: String
    public let faction: Faction
    public let weapon: Weapon
    public let gadget: Gadget
    public let voiceLines: [VoiceLine]

    public func line(for trigger: VoiceLineTrigger) -> VoiceLine? {
        voiceLines.first { $0.trigger == trigger }
    }

    public var fullTitle: String { "\(rank) \(name)" }
}

extension PlayableCharacter {
    private static func lines(_ id: String, _ pairs: [(VoiceLineTrigger, String)]) -> [VoiceLine] {
        pairs.map { VoiceLine(key: "\(id).\($0.0.rawValue)", trigger: $0.0, english: $0.1) }
    }

    public static let artie = PlayableCharacter(
        id: "artie", rank: "Private First Class", name: "Arthur \"Artie\" Miller", age: 21,
        role: "Radio Operator", faction: .unitedStates, weapon: .thompsonM1A1, gadget: .radio,
        voiceLines: lines("artie", [
            (.deploy, "Static's awful in this fog, Sarge. Keep your head down."),
            (.underHeavyFire, "They've got us pinned! Somebody cover me—I'm calling in mortar smoke!"),
            (.lowAmmo, "Last clip! Make 'em count!"),
            (.sector9, "HQ isn't answering... it's just us on this bridge. Dig in!"),
        ]))

    public static let lukas = PlayableCharacter(
        id: "lukas", rank: "Unteroffizier", name: "Lukas Weber", age: 28,
        role: "Combat Engineer (Pionier)", faction: .germany, weapon: .mp40, gadget: .demolitionKit,
        voiceLines: lines("lukas", [
            (.deploy, "Watch your spacing. Mortars love a bunched-up squad."),
            (.underHeavyFire, "Suppress that ridge! Keep their heads down while I set the charges!"),
            (.lowAmmo, "Magazine empty! Cover me!"),
            (.sector9, "Charges are wired, Herr Hauptmann—give me thirty seconds to get our boys across before I blow it!"),
        ]))

    public static let nadia = PlayableCharacter(
        id: "nadia", rank: "Serzhant", name: "Nadia Rostova", age: 24,
        role: "Designated Sniper", faction: .sovietUnion, weapon: .mosinNagantScoped, gadget: .flareGun,
        voiceLines: lines("nadia", [
            (.deploy, "Wind is shifting east. Adjusting two clicks."),
            (.underHeavyFire, "Flank left! They are walking artillery onto our trench!"),
            (.lowAmmo, "Reloading! Stay out of my line of fire."),
            (.sector9, "The bridge is a killzone. No step back—push forward!"),
        ]))

    public static let kenji = PlayableCharacter(
        id: "kenji", rank: "Jōtōhei", name: "Kenji Takahashi", age: 22,
        role: "Field Medic & Scout", faction: .japan, weapon: .arisakaType38Carbine, gadget: .traumaKit,
        voiceLines: lines("kenji", [
            (.deploy, "Move quietly through the tall grass. Do not draw fire unnecessarily."),
            (.underHeavyFire, "Keep your head low! Hold pressure on that wound—I am right here!"),
            (.lowAmmo, "Stripper clip in—watch the left flank!"),
            (.sector9, "The wounded cannot cross if the bridge falls! Hold this position!"),
        ]))

    public static let roster: [PlayableCharacter] = [.artie, .lukas, .nadia, .kenji]

    public static func named(_ id: String) -> PlayableCharacter? {
        roster.first { $0.id == id }
    }
}
