/// The four armies from the design document.
///
/// Which factions are allied (and who fights whom at Sector 9) is still an
/// open design question, so factions do not decide teams. Each mission
/// assigns soldiers to teams explicitly.
public enum Faction: String, CaseIterable, Sendable {
    case unitedStates
    case germany
    case sovietUnion
    case japan

    public var armyName: String {
        switch self {
        case .unitedStates: "U.S. Army, 29th Infantry Division"
        case .germany: "Wehrmacht, Panzergrenadier Regiment"
        case .sovietUnion: "Red Army, 7th Guards Rifle Division"
        case .japan: "Imperial Japanese Army, Detached Expeditionary Unit"
        }
    }

    /// Language used for "Authentic Voices" mode (BCP 47 code).
    public var nativeLanguage: String {
        switch self {
        case .unitedStates: "en"
        case .germany: "de"
        case .sovietUnion: "ru"
        case .japan: "ja"
        }
    }
}
