import EnlistedCore

// Placeholder until the Sector 9 mission simulation lands: prints the roster.
print("Echoes of the Enlisted — roster")
for character in PlayableCharacter.roster {
    print("- \(character.fullTitle), \(character.role) (\(character.faction.armyName))")
    print("  Weapon: \(character.weapon.name). Gadget: \(character.gadget.displayName).")
    if let line = character.line(for: .sector9) {
        print("  Sector 9: \"\(line.english)\"")
    }
}
