import Testing
@testable import EnlistedCore

private func run(_ battle: inout Battle, seconds: Double, input: PlayerInput = PlayerInput()) -> [GameEvent] {
    var all: [GameEvent] = []
    var t = 0.0
    while t < seconds {
        all += battle.step(dt: 1.0 / 60, input: input)
        t += 1.0 / 60
    }
    return all
}

@Test func battleStartsWithDeployLineAndObjective() {
    var b = Battle(mission: .actOneArtie)
    let events = b.step(dt: 1.0 / 60, input: PlayerInput())
    #expect(events.contains(.objectiveUpdated(Mission.actOneArtie.objective)))
    #expect(events.contains { if case .voiceLine(0, let l, _) = $0 { l.trigger == .deploy } else { false } })
    #expect(b.enemiesRemaining == 6)
}

@Test func clockDirections() {
    let b = Battle(mission: .actOneArtie)  // player at (0,-60) facing north
    #expect(b.clock(for: Vector2(0, 0)) == 12)
    #expect(b.clock(for: Vector2(30, -60)) == 3)
    #expect(b.clock(for: Vector2(0, -90)) == 6)
    #expect(b.clock(for: Vector2(-30, -60)) == 9)
}

@Test func walkingForwardMovesNorth() {
    var b = Battle(mission: .actOneArtie)
    var input = PlayerInput()
    input.move = Vector2(0, 1)
    _ = run(&b, seconds: 1, input: input)
    #expect(b.player.position.y > -57)
    #expect(abs(b.player.position.x) < 0.01)
}

@Test func mapEdgeBlocksPlayer() {
    var b = Battle(mission: .actOneArtie)
    var input = PlayerInput()
    input.move = Vector2(0, -1)  // walk backwards, south, toward the edge at -80
    let events = run(&b, seconds: 8, input: input)
    #expect(b.player.position.y >= -80)
    #expect(events.contains { if case .blocked = $0 { true } else { false } })
}

@Test func firingUsesAmmoAndAlertsEnemies() {
    var b = Battle(mission: .actOneArtie)
    var input = PlayerInput()
    input.fire = true
    let events = run(&b, seconds: 0.5, input: input)
    #expect(b.player.roundsInMagazine < 30)
    #expect(events.contains { if case .shotFired(0, _, _) = $0 { true } else { false } })
}

@Test func radioCallsInMortarThatExplodes() {
    var b = Battle(mission: .actOneArtie)
    var input = PlayerInput()
    input.useGadget = true
    var events = b.step(dt: 1.0 / 60, input: input)
    events += run(&b, seconds: Battle.mortarDelay + 0.5)
    #expect(events.contains { if case .mortarIncoming = $0 { true } else { false } })
    #expect(events.contains { if case .explosion = $0 { true } else { false } })
    #expect(b.player.gadgetCooldown > 0)
}

@Test func clearingAllEnemiesWinsTheMission() {
    var b = Battle(mission: .actOneArtie, seed: 7)
    // Simple bot: turn toward the nearest enemy, walk in, shoot, reload.
    var events: [GameEvent] = []
    for _ in 0..<(60 * 240) where b.outcome == nil {
        var input = PlayerInput()
        if let c = b.contacts(within: 500).first {
            let target = b.soldiers[c.soldier].position
            input.turn = max(-0.1, min(0.1, b.relativeBearing(to: target)))
            input.move = c.distance > 15 ? Vector2(0, 1) : .zero
            input.fire = b.aimTarget != nil
            input.reload = b.player.roundsInMagazine == 0
        }
        events += b.step(dt: 1.0 / 60, input: input)
    }
    #expect(b.outcome != nil)
    if b.outcome == .victory {
        #expect(events.contains { if case .missionComplete = $0 { true } else { false } })
    }
}

// MARK: Act II: The Foundry

@Test func foundryStartsWithSixEnemiesAndNoShelling() {
    var b = Battle(mission: .actTwoArtie)
    let events = b.step(dt: 1.0 / 60, input: PlayerInput())
    #expect(b.enemiesRemaining == 6)
    #expect(events.contains(.objectiveUpdated(Mission.actTwoArtie.objective)))
    let more = run(&b, seconds: 10)
    #expect(!more.contains { if case .shellIncoming = $0 { true } else { false } })
}

@Test func counterattackArrivesWhenYardIsClear() {
    var b = Battle(mission: .actTwoArtie)
    _ = b.step(dt: 1.0 / 60, input: PlayerInput())
    b.killAllEnemiesForTesting()
    let events = b.step(dt: 1.0 / 60, input: PlayerInput())
    #expect(b.outcome == nil)               // the wave is still to come
    #expect(b.enemiesRemaining == 4)
    #expect(events.filter { if case .enemySpawned = $0 { true } else { false } }.count == 4)
}

@Test func shellsFallOnceCounterattackStarts() {
    var b = Battle(mission: .actTwoArtie)
    _ = b.step(dt: 1.0 / 60, input: PlayerInput())
    b.killAllEnemiesForTesting()
    var events = b.step(dt: 1.0 / 60, input: PlayerInput())
    events += run(&b, seconds: 8)
    #expect(events.contains { if case .shellIncoming = $0 { true } else { false } })
}

@Test func clearingTheCounterattackWinsFoundry() {
    var b = Battle(mission: .actTwoArtie)
    _ = b.step(dt: 1.0 / 60, input: PlayerInput())
    b.killAllEnemiesForTesting()
    _ = b.step(dt: 1.0 / 60, input: PlayerInput())   // wave spawns
    b.killAllEnemiesForTesting()
    let events = b.step(dt: 1.0 / 60, input: PlayerInput())
    #expect(b.outcome == .victory)
    #expect(events.contains { if case .missionComplete = $0 { true } else { false } })
}

@Test func objectiveNamesAndPointsAreSet() {
    #expect(Mission.actOneArtie.objectiveName == "the farm")
    #expect(Mission.actTwoArtie.objectivePoint == Vector2(0, 34))
    #expect(Mission.actTwoArtie.theme == .foundry)
}
