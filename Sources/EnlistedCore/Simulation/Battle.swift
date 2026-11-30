import Foundation

/// What the player is doing this frame. Movement is relative to where the
/// player is facing.
public struct PlayerInput: Sendable {
    /// x = strafe right, y = forward. Each in -1...1.
    public var move: Vector2 = .zero
    /// Radians to turn this frame, positive = clockwise (to the right).
    public var turn: Double = 0
    /// Trigger held down.
    public var fire = false
    public var reload = false
    public var useGadget = false

    public init() {}
}

public enum BattleOutcome: Equatable, Sendable {
    case victory
    case defeat
}

/// A contact the player can ask about ("scan"), described the way a soldier
/// would call it out: clock direction and distance.
public struct Contact: Sendable, Equatable {
    public let soldier: SoldierID
    /// 12 = straight ahead, 3 = right, 6 = behind, 9 = left.
    public let clock: Int
    public let distance: Double

    public var callout: String { "\(clock) o'clock, \(Int(distance.rounded())) meters" }
}

/// One mission's worth of simulation. Pure logic: no graphics, no sound.
/// The app calls `step` every frame and turns the returned events into
/// sound, visuals, haptics and VoiceOver announcements.
public struct Battle: Sendable {
    public static let playerTeam = 0
    public static let enemyTeam = 1

    public let mission: Mission
    public private(set) var soldiers: [Soldier] = []
    public let playerID: SoldierID = 0
    /// Clockwise from north, radians.
    public private(set) var playerHeading: Double
    public private(set) var time: Double = 0
    public private(set) var outcome: BattleOutcome?

    // Tuning
    public static let playerSpeed = 4.0
    public static let enemySpeed = 2.2
    /// Half-angle of the aim-assist cone, radians.
    public static let aimCone = 14.0 * .pi / 180
    public static let mortarDelay = 4.0
    public static let mortarRadius = 10.0
    public static let mortarDamage = 140.0
    public static let mortarRange = 70.0
    public static let alertRadius = 40.0
    public static let gunfireAlertRadius = 70.0
    /// Enemy artillery: seconds between shells, flight time, and how far from the player they land.
    public static let shellInterval: ClosedRange<Double> = 5...8
    public static let shellDelay = 3.0
    public static let shellDistance: ClosedRange<Double> = 6...24

    private var rng: SeededRandom
    /// A mortar shell, artillery shell or demolition charge waiting to go off.
    private struct Strike: Sendable {
        var target: Vector2
        var impactTime: Double
        var radius: Double
        var damage: Double
        /// The player's own mortars and charges never hurt the player.
        var hurtsPlayer: Bool
        var isCharge: Bool
    }

    public static let chargeFuse = 4.0
    public static let chargeRadius = 8.0
    public static let chargeDamage = 160.0
    public static let chargeThrowRange = 15.0
    public static let flareRange = 60.0
    public static let flareMarkRadius = 25.0
    public static let flareMarkTime = 20.0
    public static let fieldKitHeal = 50.0

    private var strikes: [Strike] = []
    /// Lukas, Act III: the waves are down and the eastern span needs a charge.
    public private(set) var awaitingCharge = false
    private var pendingWaves: [Wave]
    private var shelling = false
    private var nextShellTime = 0.0
    private var lastBlockedTime = -10.0
    private var started = false

    public init(mission: Mission, seed: UInt64 = 1944) {
        self.mission = mission
        self.rng = SeededRandom(seed: seed)
        self.pendingWaves = mission.waves
        self.playerHeading = mission.playerStartHeading
        soldiers.append(Soldier(
            id: playerID, name: mission.character.fullTitle, team: Self.playerTeam,
            weapon: mission.character.weapon, position: mission.playerStart,
            character: mission.character))
        for (i, spawn) in mission.enemySpawns.enumerated() {
            soldiers.append(Soldier(
                id: i + 1, name: "Enemy rifleman", team: Self.enemyTeam,
                weapon: .serviceRifle, position: spawn))
        }
    }

    // MARK: Queries

    public var player: Soldier { soldiers[playerID] }

    public var enemiesRemaining: Int {
        soldiers.filter { $0.team == Self.enemyTeam && $0.isActive }.count
    }

    /// Unit vector the player is facing.
    public var playerForward: Vector2 { Vector2(sin(playerHeading), cos(playerHeading)) }

    /// Angle from the player's facing to `point`, in -pi...pi, positive = to the right.
    public func relativeBearing(to point: Vector2) -> Double {
        let d = point - player.position
        let bearing = atan2(d.x, d.y)
        var rel = bearing - playerHeading
        while rel > .pi { rel -= 2 * .pi }
        while rel < -.pi { rel += 2 * .pi }
        return rel
    }

    public func clock(for point: Vector2) -> Int {
        var rel = relativeBearing(to: point)
        if rel < 0 { rel += 2 * .pi }
        let hour = Int((rel / (2 * .pi) * 12).rounded()) % 12
        return hour == 0 ? 12 : hour
    }

    /// Living enemies, nearest first.
    public func contacts(within range: Double = 90) -> [Contact] {
        soldiers
            .filter { $0.team == Self.enemyTeam && $0.isActive }
            .map { Contact(soldier: $0.id, clock: clock(for: $0.position),
                           distance: player.position.distance(to: $0.position)) }
            .filter { $0.distance <= range }
            .sorted { $0.distance < $1.distance }
    }

    /// The enemy the player's shots would go to right now, if any.
    public var aimTarget: SoldierID? {
        var best: (id: SoldierID, angle: Double)?
        for s in soldiers where s.team == Self.enemyTeam && s.isActive {
            let d = player.position.distance(to: s.position)
            guard d <= player.weapon.maxRange * 1.4 else { continue }
            let a = abs(relativeBearing(to: s.position))
            if a <= Self.aimCone, a < (best?.angle ?? .infinity) { best = (s.id, a) }
        }
        return best?.id
    }

    // MARK: Simulation

    public mutating func step(dt: Double, input: PlayerInput) -> [GameEvent] {
        var events: [GameEvent] = []
        if !started {
            started = true
            events.append(.objectiveUpdated(mission.objective))
            speak(playerID, mission.openingLine, force: true, into: &events)
        }
        guard outcome == nil else { return events }
        time += dt

        tickTimers(dt: dt, into: &events)
        updatePlayer(dt: dt, input: input, into: &events)
        updateEnemies(dt: dt, into: &events)
        updateShelling(into: &events)
        resolveStrikes(into: &events)
        updateWaves(into: &events)
        checkOutcome(into: &events)
        return events
    }

    /// Test helper: removes every living enemy without raising events.
    mutating func killAllEnemiesForTesting() {
        for i in soldiers.indices where soldiers[i].team == Self.enemyTeam {
            soldiers[i].health = 0
            soldiers[i].life = .dead
        }
    }

    /// The next wave arrives once every enemy on the field is dead.
    private mutating func updateWaves(into events: inout [GameEvent]) {
        guard let wave = pendingWaves.first, enemiesRemaining == 0 else { return }
        pendingWaves.removeFirst()
        for spawn in wave.spawns {
            let id = soldiers.count   // ids are indexes into `soldiers`
            var s = Soldier(id: id, name: "Enemy rifleman", team: Self.enemyTeam,
                            weapon: .serviceRifle, position: spawn)
            s.isAware = true
            s.nextAIShotTime = time + Double.random(in: 1.0...2.0, using: &rng)
            soldiers.append(s)
            events.append(.enemySpawned(id, at: spawn))
        }
        events.append(.objectiveUpdated(wave.message))
        if wave.startsShelling {
            shelling = true
            nextShellTime = time + 4
        }
    }

    /// Enemy artillery drops a shell near the player every few seconds.
    private mutating func updateShelling(into events: inout [GameEvent]) {
        guard shelling, enemiesRemaining > 0, player.isActive, time >= nextShellTime else { return }
        nextShellTime = time + Double.random(in: Self.shellInterval, using: &rng)
        let angle = Double.random(in: 0..<(2 * .pi), using: &rng)
        let distance = Double.random(in: Self.shellDistance, using: &rng)
        let target = player.position + Vector2(sin(angle), cos(angle)) * distance
        strikes.append(Strike(target: target, impactTime: time + Self.shellDelay,
                              radius: Self.mortarRadius, damage: Self.mortarDamage,
                              hurtsPlayer: true, isCharge: false))
        events.append(.shellIncoming(target: target, secondsUntilImpact: Self.shellDelay))
    }

    private mutating func tickTimers(dt: Double, into events: inout [GameEvent]) {
        for i in soldiers.indices {
            soldiers[i].fireCooldown = max(0, soldiers[i].fireCooldown - dt)
            soldiers[i].gadgetCooldown = max(0, soldiers[i].gadgetCooldown - dt)
            soldiers[i].markedRemaining = max(0, soldiers[i].markedRemaining - dt)
            if soldiers[i].reloadRemaining > 0 {
                soldiers[i].reloadRemaining -= dt
                if soldiers[i].reloadRemaining <= 0 {
                    soldiers[i].reloadRemaining = 0
                    let needed = soldiers[i].weapon.magazineSize - soldiers[i].roundsInMagazine
                    let taken = min(needed, soldiers[i].reserveRounds)
                    soldiers[i].roundsInMagazine += taken
                    soldiers[i].reserveRounds -= taken
                    events.append(.reloadFinished(soldiers[i].id))
                }
            }
        }
    }

    private mutating func updatePlayer(dt: Double, input: PlayerInput, into events: inout [GameEvent]) {
        guard soldiers[playerID].isActive else { return }
        playerHeading += input.turn
        playerHeading = playerHeading.truncatingRemainder(dividingBy: 2 * .pi)
        if playerHeading < 0 { playerHeading += 2 * .pi }

        // Move relative to facing.
        var m = input.move
        if m.length > 1 { m = m.normalized }
        if m.length > 0.05 {
            let fwd = playerForward
            let right = Vector2(fwd.y, -fwd.x)
            let delta = (fwd * m.y + right * m.x) * (Self.playerSpeed * dt)
            var p = soldiers[playerID].position + delta
            let e = mission.halfExtent
            let w = min(e, mission.corridorHalfWidth ?? e)
            let clamped = Vector2(min(max(p.x, -e), e), min(max(p.y, -w), w))
            if clamped != p {
                p = clamped
                if time - lastBlockedTime > 1.5 {
                    lastBlockedTime = time
                    events.append(.blocked(playerID, at: p))
                }
            }
            soldiers[playerID].position = p
        }

        if input.reload { startReload(playerID, into: &events) }

        if input.fire {
            fire(from: playerID, at: aimTarget, into: &events)
        }

        if input.useGadget, let gadget = soldiers[playerID].gadget, soldiers[playerID].gadgetCooldown <= 0 {
            useGadget(gadget, into: &events)
        }
    }

    private mutating func useGadget(_ gadget: Gadget, into events: inout [GameEvent]) {
        let pos = player.position
        switch gadget {
        case .radio:
            // Mortar on the aimed enemy, else the nearest enemy in range, else 40 m ahead.
            let target: Vector2
            if let id = aimTarget {
                target = soldiers[id].position
            } else if let c = contacts(within: Self.mortarRange).first {
                target = soldiers[c.soldier].position
            } else {
                target = pos + playerForward * 40
            }
            strikes.append(Strike(target: target, impactTime: time + Self.mortarDelay,
                                  radius: Self.mortarRadius, damage: Self.mortarDamage,
                                  hurtsPlayer: false, isCharge: false))
            events.append(.mortarIncoming(target: target, secondsUntilImpact: Self.mortarDelay))
            alertEnemies(near: pos, radius: Self.gunfireAlertRadius, into: &events)

        case .demolitionKit:
            // Thrown at a close target, otherwise planted a few steps ahead.
            var target = pos + playerForward * 3
            if let id = aimTarget, soldiers[id].position.distance(to: pos) <= Self.chargeThrowRange {
                target = soldiers[id].position
            }
            strikes.append(Strike(target: target, impactTime: time + Self.chargeFuse,
                                  radius: Self.chargeRadius, damage: Self.chargeDamage,
                                  hurtsPlayer: false, isCharge: true))
            events.append(.chargePlanted(by: playerID, at: target, fuse: Self.chargeFuse))

        case .flareGun:
            let target: Vector2
            if let id = aimTarget {
                target = soldiers[id].position
            } else {
                target = pos + playerForward * Self.flareRange
            }
            events.append(.flareLaunched(by: playerID, at: target))
            for i in soldiers.indices
            where soldiers[i].team == Self.enemyTeam && soldiers[i].isActive
                && soldiers[i].position.distance(to: target) <= Self.flareMarkRadius {
                soldiers[i].markedRemaining = Self.flareMarkTime
                events.append(.enemyMarked(soldiers[i].id, at: soldiers[i].position))
            }

        case .traumaKit:
            let missing = player.maxHealth - player.health
            guard missing > 0.5 else {
                events.append(.healed(playerID, amount: 0))
                return   // no cooldown when there was nothing to patch
            }
            let amount = min(Self.fieldKitHeal, missing)
            soldiers[playerID].health += amount
            events.append(.healed(playerID, amount: amount))
        }
        soldiers[playerID].gadgetCooldown = gadget.cooldown
    }

    private mutating func updateEnemies(dt: Double, into events: inout [GameEvent]) {
        let playerPos = player.position
        let playerAlive = player.isActive
        for i in soldiers.indices where soldiers[i].team == Self.enemyTeam && soldiers[i].isActive {
            let d = soldiers[i].position.distance(to: playerPos)
            if !soldiers[i].isAware, d <= Self.alertRadius {
                alert(i, into: &events)
            }
            guard soldiers[i].isAware, playerAlive else { continue }

            // Close to a comfortable firing range, then hold and shoot.
            let preferred = soldiers[i].weapon.maxRange * 0.35
            if d > preferred {
                let dir = (playerPos - soldiers[i].position).normalized
                soldiers[i].position += dir * (Self.enemySpeed * dt)
            }

            if soldiers[i].roundsInMagazine == 0 {
                startReload(soldiers[i].id, into: &events)
            } else if time >= soldiers[i].nextAIShotTime, d <= soldiers[i].weapon.maxRange {
                soldiers[i].nextAIShotTime = time + Double.random(in: 1.6...3.2, using: &rng)
                fire(from: soldiers[i].id, at: playerID, into: &events)
            }
        }
    }

    private mutating func alert(_ index: Int, into events: inout [GameEvent]) {
        soldiers[index].isAware = true
        // Short reaction time before the first shot.
        soldiers[index].nextAIShotTime = time + Double.random(in: 1.0...2.0, using: &rng)
        events.append(.enemyAlerted(soldiers[index].id, at: soldiers[index].position))
    }

    private mutating func alertEnemies(near point: Vector2, radius: Double, into events: inout [GameEvent]) {
        for i in soldiers.indices
        where soldiers[i].team == Self.enemyTeam && soldiers[i].isActive && !soldiers[i].isAware
            && soldiers[i].position.distance(to: point) <= radius {
            alert(i, into: &events)
        }
    }

    private mutating func startReload(_ id: SoldierID, into events: inout [GameEvent]) {
        let s = soldiers[id]
        guard s.isActive, !s.isReloading, s.roundsInMagazine < s.weapon.magazineSize else { return }
        guard s.reserveRounds > 0 else {
            if s.roundsInMagazine == 0 { events.append(.outOfAmmo(id)) }
            return
        }
        soldiers[id].reloadRemaining = s.weapon.reloadTime
        events.append(.reloadStarted(id, at: s.position))
        if s.reserveRounds <= s.weapon.magazineSize {
            speak(id, .lowAmmo, into: &events)
        }
    }

    private mutating func fire(from shooterID: SoldierID, at targetID: SoldierID?, into events: inout [GameEvent]) {
        let shooter = soldiers[shooterID]
        guard shooter.isActive, !shooter.isReloading, shooter.fireCooldown <= 0 else { return }
        guard shooter.roundsInMagazine > 0 else {
            startReload(shooterID, into: &events)
            return
        }
        soldiers[shooterID].roundsInMagazine -= 1
        soldiers[shooterID].fireCooldown = shooter.weapon.fireInterval
        events.append(.shotFired(shooter: shooterID, weaponID: shooter.weapon.id, from: shooter.position))

        if shooterID == playerID {
            alertEnemies(near: shooter.position, radius: Self.gunfireAlertRadius, into: &events)
        }

        guard let targetID, soldiers[targetID].isActive else { return }
        let target = soldiers[targetID]
        let d = shooter.position.distance(to: target.position)
        var chance = shooter.weapon.baseAccuracy * max(0, 1 - d / shooter.weapon.maxRange)
        if shooterID == playerID {
            if target.isMarked { chance += 0.25 }   // lit up by Nadia's flare
            chance = min(0.95, chance + 0.2)        // aim assist
        } else {
            chance *= 0.55                      // enemies are worse shots than the hero
        }

        if targetID == playerID { noteIncomingFire(into: &events) }

        if Double.random(in: 0..<1, using: &rng) < chance {
            damage(targetID, by: shooterID, amount: shooter.weapon.damage, into: &events)
        } else {
            events.append(.missed(target: targetID, by: shooterID, at: target.position))
        }
    }

    private mutating func noteIncomingFire(into events: inout [GameEvent]) {
        soldiers[playerID].recentIncomingShots.append(time)
        soldiers[playerID].recentIncomingShots.removeAll { time - $0 > 3 }
        if soldiers[playerID].recentIncomingShots.count >= 3 {
            speak(playerID, .underHeavyFire, into: &events)
        }
    }

    private mutating func damage(_ id: SoldierID, by attacker: SoldierID, amount: Double, into events: inout [GameEvent]) {
        guard soldiers[id].isActive else { return }
        soldiers[id].health -= amount
        let pos = soldiers[id].position
        events.append(.hit(target: id, by: attacker, damage: amount, at: pos))
        if soldiers[id].health <= 0 {
            soldiers[id].health = 0
            soldiers[id].life = .dead
            events.append(.killed(id, at: pos))
            if soldiers[id].team == Self.enemyTeam {
                let left = enemiesRemaining
                if left > 0 {
                    events.append(.objectiveUpdated(left == 1 ? "1 enemy remaining." : "\(left) enemies remaining."))
                }
            }
        }
        if soldiers[id].team == Self.enemyTeam, !soldiers[id].isAware, soldiers[id].isActive {
            if let i = soldiers.firstIndex(where: { $0.id == id }) { alert(i, into: &events) }
        }
    }

    private mutating func resolveStrikes(into events: inout [GameEvent]) {
        let due = strikes.filter { $0.impactTime <= time }
        strikes.removeAll { $0.impactTime <= time }
        for strike in due {
            events.append(.explosion(at: strike.target, radius: strike.radius))
            for s in soldiers where s.isActive {
                if s.id == playerID, !strike.hurtsPlayer { continue }
                let d = s.position.distance(to: strike.target)
                guard d < strike.radius else { continue }
                let falloff = 1 - d / strike.radius
                damage(s.id, by: playerID, amount: strike.damage * falloff, into: &events)
            }
            if strike.isCharge, awaitingCharge, outcome == nil,
               case let .plantCharge(point, radius, _) = mission.finale,
               strike.target.distance(to: point) <= radius {
                awaitingCharge = false
                events.append(.structureDestroyed(name: "the eastern span", at: point))
                win(into: &events)
            }
        }
    }

    private mutating func checkOutcome(into events: inout [GameEvent]) {
        guard outcome == nil else { return }
        if !player.isActive {
            outcome = .defeat
            events.append(.missionFailed("You are down. The position is lost."))
        } else if enemiesRemaining == 0, pendingWaves.isEmpty {
            switch mission.finale {
            case .none:
                win(into: &events)
            case let .collapse(point):
                events.append(.structureDestroyed(name: "the eastern span", at: point))
                win(into: &events)
            case let .plantCharge(_, _, objective):
                if !awaitingCharge {
                    awaitingCharge = true
                    events.append(.objectiveUpdated(objective))
                }
            }
        }
    }

    private mutating func win(into events: inout [GameEvent]) {
        outcome = .victory
        events.append(.missionComplete(mission.completionText))
    }

    private mutating func speak(_ id: SoldierID, _ trigger: VoiceLineTrigger, force: Bool = false,
                                into events: inout [GameEvent]) {
        guard let line = soldiers[id].character?.line(for: trigger) else { return }
        guard force || time >= soldiers[id].nextVoiceLineTime else { return }
        soldiers[id].nextVoiceLineTime = time + 8
        events.append(.voiceLine(id, line, at: soldiers[id].position))
    }
}
