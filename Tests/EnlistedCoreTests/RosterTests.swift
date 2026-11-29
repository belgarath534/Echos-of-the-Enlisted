import Testing
@testable import EnlistedCore

@Test func rosterHasFourCharactersWithAllVoiceLines() {
    #expect(PlayableCharacter.roster.count == 4)
    for character in PlayableCharacter.roster {
        for trigger in VoiceLineTrigger.allCases {
            #expect(character.line(for: trigger) != nil, "\(character.id) missing \(trigger)")
        }
    }
}

@Test func eachFactionAppearsOnce() {
    let factions = Set(PlayableCharacter.roster.map(\.faction))
    #expect(factions == Set(Faction.allCases))
}

@Test func seededRandomIsRepeatable() {
    var a = SeededRandom(seed: 42), b = SeededRandom(seed: 42)
    #expect((0..<5).map { _ in a.next() } == (0..<5).map { _ in b.next() })
}

@Test func soldierStartsWithFullMagazine() {
    let s = Soldier(id: 1, name: "Artie", team: 0, weapon: .thompsonM1A1, position: .zero, character: .artie)
    #expect(s.roundsInMagazine == 30)
    #expect(s.isActive)
    #expect(s.gadget == .radio)
}

@Test func eventPositionsForSpatialAudio() {
    let p = Vector2(3, 4)
    #expect(GameEvent.explosion(at: p, radius: 5).position == p)
    #expect(GameEvent.objectiveUpdated("Hold").position == nil)
    #expect(Vector2.zero.distance(to: p) == 5)
}
