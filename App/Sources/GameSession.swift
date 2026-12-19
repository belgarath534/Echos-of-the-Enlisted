import EnlistedCore
import GameController
import Observation
import RealityKit
import UIKit

struct RadarDot: Identifiable, Equatable {
    let id: Int
    /// -1...1 across the radar; up (negative y) is straight ahead.
    let x: Double
    let y: Double
    let isObjective: Bool
}

/// Runs one mission: owns the simulation, the 3D scene and the audio, reads
/// touch and game-controller input, and publishes HUD state for SwiftUI.
@MainActor @Observable
final class GameSession {
    // MARK: HUD state

    private(set) var health = 100
    private(set) var rounds = 0
    private(set) var reserve = 0
    private(set) var isReloading = false
    private(set) var enemiesRemaining = 0
    private(set) var objective = ""
    private(set) var toast: String?
    private(set) var gadgetCooldown = 0
    private(set) var aimLocked = false
    private(set) var outcome: BattleOutcome?
    private(set) var outcomeText = ""
    private(set) var damageFlash = 0.0
    /// Screen-reader controls: true while auto-walking toward the objective.
    private(set) var autoWalking = false
    /// Shoots by itself whenever you are lined up on an enemy, and reloads
    /// when the magazine runs dry. On by default in screen reader mode.
    private(set) var autoFire = GameSession.savedAutoFire
    private(set) var radarDots: [RadarDot] = []
    /// 0 = normal view, 1 = 2x zoom, 2 = 4x zoom.
    private(set) var zoomLevel = 0
    var isPaused = false

    // MARK: Input from the touch controls

    @ObservationIgnored var stick: Vector2 = .zero
    @ObservationIgnored var pendingTurn: Double = 0
    @ObservationIgnored var fireHeld = false

    @ObservationIgnored let arView: ARView
    @ObservationIgnored let mission: Mission

    @ObservationIgnored private var battle: Battle
    @ObservationIgnored private let sounds = SoundBank()
    @ObservationIgnored private let world = AnchorEntity(world: .zero)
    @ObservationIgnored private let camera = PerspectiveCamera()
    @ObservationIgnored private var enemyEntities: [SoldierID: Entity] = [:]
    @ObservationIgnored private var beacon = Entity()
    @ObservationIgnored private var ambience: AudioPlaybackController?

    @ObservationIgnored private var displayLink: CADisplayLink?
    @ObservationIgnored private var lastTimestamp: CFTimeInterval = 0
    @ObservationIgnored private var burstRemaining = 0.0
    @ObservationIgnored private var reloadRequested = false
    @ObservationIgnored private var gadgetRequested = false
    @ObservationIgnored private var footstepDistance = 0.0
    @ObservationIgnored private var lastPlayerPosition: Vector2 = .zero
    @ObservationIgnored private var lastAlertAnnouncement = -10.0
    @ObservationIgnored private var toastExpiry = 0.0
    @ObservationIgnored private var lastHealthWarning = 100
    @ObservationIgnored private var gadgetWasReady = true
    @ObservationIgnored private var flareJustLaunched = false
    @ObservationIgnored private var marksThisFrame = 0
    @ObservationIgnored private var pad = PadState()
    @ObservationIgnored private var stepRemaining = 0.0
    /// Gesture controls: keep walking forward until told to stop.
    @ObservationIgnored private var freeWalking = false
    @ObservationIgnored private var stepDirection = 1.0
    @ObservationIgnored private var lastWalkCallout = 0

    @ObservationIgnored private let lightHaptic = UIImpactFeedbackGenerator(style: .light)
    @ObservationIgnored private let heavyHaptic = UIImpactFeedbackGenerator(style: .heavy)
    @ObservationIgnored private let selectionHaptic = UISelectionFeedbackGenerator()

    init(mission: Mission) {
        self.mission = mission
        self.battle = Battle(mission: mission, seed: UInt64.random(in: 1...UInt64.max))
        arView = ARView(frame: .zero, cameraMode: .nonAR, automaticallyConfigureSession: false)
        let sky: UIColor
        switch mission.theme {
        case .farmland: sky = UIColor(red: 0.60, green: 0.62, blue: 0.63, alpha: 1)
        case .foundry: sky = UIColor(red: 0.42, green: 0.43, blue: 0.45, alpha: 1)
        case .viaduct: sky = UIColor(red: 0.26, green: 0.28, blue: 0.31, alpha: 1)
        }
        arView.environment.background = .color(sky)
        arView.renderOptions.insert(.disableMotionBlur)
        arView.scene.addAnchor(world)
        buildWorld()
        resetMissionState()
    }

    // MARK: Lifecycle

    func start() {
        guard displayLink == nil else { return }
        let proxy = DisplayLinkProxy { [weak self] link in
            MainActor.assumeIsolated { self?.tick(link) }
        }
        let link = CADisplayLink(target: proxy, selector: #selector(DisplayLinkProxy.tick(_:)))
        link.add(to: .main, forMode: .common)
        displayLink = link
        lastTimestamp = 0
        let mode = UserDefaults.standard.string(forKey: "playMode") ?? ""
        if UIAccessibility.isVoiceOverRunning, mode == "screenReaderGestures" {
            announce("Gesture controls. If gestures do not work, turn the rotor to Direct Touch. " + Self.gestureHelp)
        } else if UIAccessibility.isVoiceOverRunning, mode != "visual" {
            announce("Screen reader controls are on. Walk to objective walks toward \(mission.objectiveName) and stops when enemies spot you. Walk forward takes one three meter step. Face nearest enemy turns you toward the closest enemy, then Fire.")
        }
    }

    func stop() {
        displayLink?.invalidate()
        displayLink = nil
        arView.scene.anchors.forEach { anchor in anchor.children.forEach { $0.stopAllAudio() } }
        camera.stopAllAudio()
        beacon.stopAllAudio()
    }

    func restart() {
        enemyEntities.values.forEach { $0.removeFromParent() }
        enemyEntities.removeAll()
        beacon.stopAllAudio()
        ambience?.stop()
        ambience = nil
        battle = Battle(mission: mission, seed: UInt64.random(in: 1...UInt64.max))
        resetMissionState()
    }

    private func resetMissionState() {
        outcome = nil
        outcomeText = ""
        isPaused = false
        damageFlash = 0
        lastHealthWarning = 100
        gadgetWasReady = true
        lastPlayerPosition = battle.player.position
        for s in battle.soldiers where s.team == Battle.enemyTeam {
            let e = makeSoldierEntity()
            world.addChild(e)
            enemyEntities[s.id] = e
        }
        sounds.play("war_drums_loop", on: beacon, gain: -14, loop: true)
        if mission.theme == .viaduct {
            ambience = sounds.play("rain_and_thunder_loop", on: camera, mode: .ambient, gain: -4, loop: true)
        }
        syncScene()
        refreshHUD()
    }

    // MARK: Player actions (touch, VoiceOver, controller)

    func fireBurst() { burstRemaining = 0.6 }

    private static var savedAutoFire: Bool {
        let defaults = UserDefaults.standard
        if defaults.object(forKey: "autoFire") != nil { return defaults.bool(forKey: "autoFire") }
        return (defaults.string(forKey: "playMode") ?? "").hasPrefix("screenReader")
            || (defaults.string(forKey: "playMode") == nil && UIAccessibility.isVoiceOverRunning)
    }

    func toggleAutoFire() {
        autoFire.toggle()
        UserDefaults.standard.set(autoFire, forKey: "autoFire")
        UISounds.play("menu_toggle_001")
        let text = autoFire
            ? "Auto fire on. You shoot whenever you are facing an enemy."
            : "Auto fire off. Use the Fire button to shoot."
        showToast(autoFire ? "Auto fire on" : "Auto fire off")
        announce(text, queue: false)
    }
    func reload() { reloadRequested = true }
    func useGadget() { gadgetRequested = true }

    /// This soldier's special kit (radio, charge, flare or field kit).
    var gadget: Gadget { mission.character.gadget }
    private var usesSMG: Bool { ["thompson_m1a1", "mp40"].contains(mission.character.weapon.id) }
    func snapTurn(degrees: Double) {
        pendingTurn += degrees * .pi / 180
        UISounds.play("menu_switch_001", volume: 0.4)
    }

    // MARK: Screen-reader movement (buttons instead of a drag stick)

    var objectivePoint: Vector2? { mission.objectivePoint }

    /// Compass direction the player is facing.
    var facingName: String {
        let names = ["north", "north-east", "east", "south-east", "south", "south-west", "west", "north-west"]
        let i = Int((battle.playerHeading / (.pi / 4)).rounded())
        return names[((i % 8) + 8) % 8]
    }

    // MARK: Zoom (visual mode)

    private static let fieldsOfView: [Float] = [70, 35, 18]
    private static let turnScales: [Double] = [1, 0.5, 0.25]

    /// Slower turning while zoomed, so aiming stays controllable.
    var turnScale: Double { Self.turnScales[zoomLevel] }
    /// What the zoom button will do next.
    var zoomButtonTitle: String { ["Zoom 2x", "Zoom 4x", "Zoom off"][zoomLevel] }

    func cycleZoom() {
        zoomLevel = (zoomLevel + 1) % Self.fieldsOfView.count
        camera.camera.fieldOfViewInDegrees = Self.fieldsOfView[zoomLevel]
        UISounds.play("menu_tick_001")
        showToast(zoomLevel == 0 ? "Zoom off" : "Zoom \(zoomLevel * 2)x")
    }

    static let gestureHelp = "Gestures: swipe up with one finger to start walking, swipe down to stop, or step back if you are already stopped. Swipe left or right to turn. Tap to fire. Two-finger double tap to scan for enemies. Two-finger swipe down to face the nearest enemy. Two-finger swipe up to walk to the objective. Two-finger swipe left to use your gadget, two-finger swipe right to reload. Touch and hold for one second to pause."

    // MARK: Gesture controls

    func startWalking() {
        guard outcome == nil, !isPaused else { return }
        autoWalking = false
        stepRemaining = 0
        if !freeWalking { announce("Walking.", queue: false) }
        freeWalking = true
    }

    func stopOrStepBack() {
        guard outcome == nil, !isPaused else { return }
        if autoWalking || freeWalking || stepRemaining > 0 {
            cancelWalking(say: "Stopped.")
        } else {
            stepBack()
        }
    }

    func pause() {
        guard outcome == nil else { return }
        cancelWalking(say: nil)
        isPaused = true
        announce("Paused.", queue: false)
    }

    func stepForward() {
        guard outcome == nil, !isPaused else { return }
        autoWalking = false
        freeWalking = false
        stepDirection = 1
        stepRemaining += 3
    }

    func stepBack() {
        guard outcome == nil, !isPaused else { return }
        autoWalking = false
        freeWalking = false
        stepDirection = -1
        stepRemaining += 3
    }

    func toggleAutoWalk() {
        guard outcome == nil, !isPaused else { return }
        if autoWalking {
            cancelWalking(say: "Stopped.")
            return
        }
        guard let farm = objectivePoint else { return }
        let d = battle.player.position.distance(to: farm)
        if d <= 24 {
            announce("You are already at \(mission.objectiveName). Scan for enemies.")
            return
        }
        stepRemaining = 0
        freeWalking = false
        turn(toward: farm)
        autoWalking = true
        lastWalkCallout = Int(d / 10)
        announce("Walking to \(mission.objectiveName). \(Int(d.rounded())) meters.", queue: false)
    }

    func faceNearestEnemy() {
        guard outcome == nil, !isPaused else { return }
        guard let c = battle.contacts(within: 500).first else {
            announce("No enemies left.")
            return
        }
        cancelWalking(say: nil)
        turn(toward: battle.soldiers[c.soldier].position)
        let text = "Facing nearest enemy, \(Int(c.distance.rounded())) meters."
        showToast(text)
        announce(text, queue: false)
    }

    func faceObjective() {
        guard outcome == nil, !isPaused, let farm = objectivePoint else { return }
        cancelWalking(say: nil)
        turn(toward: farm)
        let d = Int(battle.player.position.distance(to: farm).rounded())
        let text = "Facing \(mission.objectiveName), \(d) meters."
        showToast(text)
        announce(text, queue: false)
    }

    private func turn(toward point: Vector2) {
        pendingTurn += battle.relativeBearing(to: point)
        UISounds.play("menu_switch_001", volume: 0.4)
    }

    private func cancelWalking(say text: String?) {
        let wasWalking = autoWalking || stepRemaining > 0 || freeWalking
        autoWalking = false
        freeWalking = false
        stepRemaining = 0
        if wasWalking, let text { announce(text, queue: false) }
    }

    /// Drives the soldier forward or back for step and auto-walk requests.
    private func applyScriptedWalk(into input: inout PlayerInput, dt: Double) {
        if freeWalking { input.move = Vector2(0, 1) }
        if stepRemaining > 0 {
            input.move = Vector2(0, stepDirection)
            stepRemaining = max(0, stepRemaining - Battle.playerSpeed * dt)
        }
        if autoWalking, let farm = objectivePoint {
            let d = battle.player.position.distance(to: farm)
            if d <= 24 {
                cancelWalking(say: "Near \(mission.objectiveName). Scan for enemies.")
            } else {
                input.move = Vector2(0, 1)
                let tens = Int(d / 10)
                if tens != lastWalkCallout {
                    lastWalkCallout = tens
                    announce("\((tens + 1) * 10) meters.", queue: false)
                }
            }
        }
    }

    func scan() {
        let contacts = battle.contacts(within: 90)
        var parts: [String] = ["Facing \(facingName)."]
        if contacts.isEmpty {
            parts.append("No contacts within 90 meters.")
        } else {
            parts.append(contacts.count == 1 ? "1 contact." : "\(contacts.count) contacts.")
            parts.append(contentsOf: contacts.prefix(3).map { $0.callout + "." })
        }
        if outcome == nil {
            let d = Int(battle.player.position.distance(to: mission.objectivePoint).rounded())
            if d > 15 {
                parts.append("Objective, \(mission.objectiveName), is at \(battle.clock(for: mission.objectivePoint)) o'clock, \(d) meters.")
            }
        }
        parts.append("Health \(health).")
        let text = parts.joined(separator: " ")
        showToast(text, duration: 4)
        announce(text, queue: false)
    }

    // MARK: Frame loop

    private func tick(_ link: CADisplayLink) {
        let now = link.timestamp
        let dt = lastTimestamp == 0 ? 1.0 / 60 : min(0.05, now - lastTimestamp)
        lastTimestamp = now

        var input = PlayerInput()
        readController(into: &input, dt: dt)

        if !isPaused, outcome == nil {
            var move = stick
            if input.move.length > move.length { move = input.move }
            input.move = move
            applyScriptedWalk(into: &input, dt: dt)
            input.turn += pendingTurn
            let autoTarget = autoFire && battle.aimTarget != nil
            input.fire = input.fire || fireHeld || burstRemaining > 0 || autoTarget
            if autoFire, battle.player.roundsInMagazine == 0, !battle.player.isReloading {
                input.reload = true
            }
            input.reload = input.reload || reloadRequested
            input.useGadget = input.useGadget || gadgetRequested
            burstRemaining = max(0, burstRemaining - dt)

            let events = battle.step(dt: dt, input: input)
            events.forEach(handle)
            if flareJustLaunched {
                flareJustLaunched = false
                let text = marksThisFrame == 0 ? "Flare up. No enemies near it."
                    : marksThisFrame == 1 ? "Flare up. 1 enemy marked." : "Flare up. \(marksThisFrame) enemies marked."
                showToast(text)
                announce(text, queue: false)
            }
            footsteps()
        }
        pendingTurn = 0
        reloadRequested = false
        gadgetRequested = false

        if damageFlash > 0 { damageFlash = max(0, damageFlash - dt * 1.5) }
        if toast != nil, battle.time > toastExpiry || (isPaused && battle.time > toastExpiry) { toast = nil }
        syncScene()
        refreshHUD()
    }

    private func footsteps() {
        let p = battle.player.position
        footstepDistance += p.distance(to: lastPlayerPosition)
        lastPlayerPosition = p
        if footstepDistance >= 1.5 {
            footstepDistance = 0
            let surface: String
            switch mission.theme {
            case .farmland: surface = "grass"
            case .foundry: surface = "concrete"
            case .viaduct: surface = "wood"
            }
            sounds.play("footstep_\(surface)_00\(Int.random(in: 0...4))", on: camera, mode: .nonSpatial, gain: -10)
        }
    }

    // MARK: Events -> sound, visuals, haptics, VoiceOver

    private func handle(_ event: GameEvent) {
        let pid = battle.playerID
        switch event {
        case let .shotFired(shooter, _, _):
            if shooter == pid {
                sounds.play(usesSMG ? "smg_shot" : "rifle_shot", on: camera, mode: .nonSpatial, gain: usesSMG ? -6 : -3)
                lightHaptic.impactOccurred(intensity: 0.5)
            } else if let e = enemyEntities[shooter] {
                sounds.play("rifle_shot", on: e, gain: 0)
                muzzleFlash(on: e)
            }

        case let .hit(target, _, _, pos):
            if target == pid {
                cancelWalking(say: nil)
                sounds.play("impactSoft_heavy_00\(Int.random(in: 0...4))", on: camera, mode: .nonSpatial, gain: 0)
                heavyHaptic.impactOccurred()
                damageFlash = 0.45
            } else {
                playOneShot("impactSoft_heavy_00\(Int.random(in: 0...4))", at: pos, gain: -2)
                if let e = enemyEntities[target] { flashHit(e) }
            }

        case let .missed(target, by, pos):
            if target == pid, let shooter = battle.soldiers.first(where: { $0.id == by }) {
                // A whiz just off to the side, toward the shooter, so you hear where it came from.
                let toward = (shooter.position - pos).normalized
                playOneShot("bullet_whiz", at: pos + toward * 2, gain: -4, height: 1.7)
            }

        case let .chargePlanted(_, target, fuse):
            playOneShot("impactMetal_medium_000", at: target, gain: 0, height: 0.3)
            let text = "Charge set. \(Int(fuse)) seconds."
            showToast(text)
            announce(text, queue: false)

        case let .flareLaunched(_, target):
            sounds.play("pistol_shot", on: camera, mode: .nonSpatial, gain: -8)
            flareJustLaunched = true
            marksThisFrame = 0
            flareLight(at: target)

        case .enemyMarked:
            marksThisFrame += 1

        case let .healed(_, amount):
            if amount <= 0 {
                showToast("Already at full health")
                announce("Already at full health.")
            } else {
                UISounds.play("menu_open_001")
                let text = "Patched up. Health \(Int(battle.player.health.rounded()))."
                showToast(text)
                announce(text, queue: false)
            }

        case let .structureDestroyed(_, pos):
            playOneShot("explosion_big", at: pos, gain: 10, height: 2, lifetime: 6)
            heavyHaptic.impactOccurred(intensity: 1)
            Task { [weak self] in
                try? await Task.sleep(for: .seconds(0.5))
                self?.playOneShot("explosion_big", at: pos, gain: 8, height: -6, lifetime: 6)
            }
            showToast("The eastern span collapses into the river!", duration: 4)
            collapseSpan()

        case let .enemySpawned(id, _):
            if enemyEntities[id] == nil {
                let e = makeSoldierEntity()
                world.addChild(e)
                enemyEntities[id] = e
            }

        case let .shellIncoming(target, seconds):
            let d = Int(battle.player.position.distance(to: target).rounded())
            let text = "Incoming! \(battle.clock(for: target)) o'clock, \(d) meters."
            showToast(text, duration: 2.5)
            announce(text, queue: false)
            Task { [weak self] in
                try? await Task.sleep(for: .seconds(max(0, seconds - 2.6)))
                self?.playOneShot("mortar_whistle", at: target, gain: 2, height: 8)
            }

        case let .killed(id, _):
            if let e = enemyEntities[id] {
                e.stopAllAudio()
                knockDown(e)
                UISounds.play("menu_confirmation_001", volume: 0.6)
            }

        case let .reloadStarted(id, _):
            if id == pid {
                sounds.play(usesSMG ? "reload_rifle" : "reload_bolt", on: camera, mode: .nonSpatial, gain: -4)
                showToast("Reloading")
            } else if let e = enemyEntities[id] {
                sounds.play("reload_bolt", on: e, gain: -4)
            }

        case let .outOfAmmo(id) where id == pid:
            UISounds.play("menu_error_001")
            showToast("Out of ammo")
            announce("Out of ammo.")

        case let .voiceLine(id, line, _) where id == pid:
            sounds.play(line.key.replacingOccurrences(of: ".", with: "_"), on: camera, mode: .nonSpatial, gain: 2)
            showToast("\u{201C}\(line.english)\u{201D}", duration: 3.5)

        case let .mortarIncoming(target, seconds):
            sounds.play("radio_call", on: camera, mode: .nonSpatial, gain: -4)
            showToast("Mortar on the way")
            announce("Mortar on the way.")
            let whistleStart = max(0, seconds - 2.6)
            Task { [weak self] in
                try? await Task.sleep(for: .seconds(whistleStart))
                self?.playOneShot("mortar_whistle", at: target, gain: 2, height: 8)
            }

        case let .explosion(pos, radius):
            playOneShot("explosion_big", at: pos, gain: 6, lifetime: 4)
            explosionFlash(at: pos, radius: Float(radius))
            let d = battle.player.position.distance(to: pos)
            heavyHaptic.impactOccurred(intensity: d < 25 ? 1 : 0.5)

        case .blocked:
            cancelWalking(say: nil)
            UISounds.play("menu_error_001", volume: 0.5)
            showToast("Edge of the battlefield")
            announce("Edge of the battlefield.")

        case let .enemyAlerted(_, pos):
            cancelWalking(say: nil)
            if battle.time - lastAlertAnnouncement > 5 {
                lastAlertAnnouncement = battle.time
                let d = Int(battle.player.position.distance(to: pos).rounded())
                let text = "Contact! \(battle.clock(for: pos)) o'clock, \(d) meters."
                showToast(text)
                announce(text)
            }

        case let .objectiveUpdated(text):
            objective = text
            announce(text)

        case let .missionComplete(text):
            finish(.victory, text: text)

        case let .missionFailed(text):
            finish(.defeat, text: text)

        default:
            break
        }
    }

    private func finish(_ result: BattleOutcome, text: String) {
        outcome = result
        outcomeText = text
        fireHeld = false
        beacon.stopAllAudio()
        if result == .victory {
            if ambience == nil {
                ambience = sounds.play("rain_and_thunder_loop", on: camera, mode: .ambient, gain: -6, loop: true)
            }
            UISounds.play("menu_confirmation_002")
            announce("Mission complete. " + text, queue: false)
        } else {
            UISounds.play("menu_error_001")
            announce("Mission failed. " + text, queue: false)
        }
    }

    // MARK: HUD

    private func refreshHUD() {
        let p = battle.player
        set(\.health, Int(p.health.rounded(.up)))
        set(\.rounds, p.roundsInMagazine)
        set(\.reserve, p.reserveRounds)
        set(\.isReloading, p.isReloading)
        set(\.enemiesRemaining, battle.enemiesRemaining)
        set(\.gadgetCooldown, Int(p.gadgetCooldown.rounded(.up)))

        let locked = battle.aimTarget != nil && outcome == nil
        if locked != aimLocked {
            aimLocked = locked
            if locked {
                UISounds.play("menu_tick_001", volume: 0.9)
                selectionHaptic.selectionChanged()
            }
        }

        updateRadar()

        let radioReady = p.gadgetCooldown <= 0
        if radioReady, !gadgetWasReady, outcome == nil { announce("\(gadget.shortName) ready.") }
        gadgetWasReady = radioReady

        for threshold in [50, 25] where health <= threshold && lastHealthWarning > threshold && health > 0 {
            lastHealthWarning = threshold
            announce("Health \(health).", queue: false)
        }
    }

    /// Top-down radar around the player, up = straight ahead. Enemies are
    /// red dots, the farm is a house; anything beyond range sits on the edge.
    private func updateRadar() {
        let range = 100.0
        let p = battle.player.position
        let fwd = battle.playerForward
        let right = Vector2(fwd.y, -fwd.x)
        func dot(_ id: Int, _ pos: Vector2, objective: Bool) -> RadarDot {
            let rel = pos - p
            var x = (rel.x * right.x + rel.y * right.y) / range
            var y = -(rel.x * fwd.x + rel.y * fwd.y) / range
            let len = (x * x + y * y).squareRoot()
            if len > 1 { x /= len; y /= len }
            return RadarDot(id: id, x: x, y: y, isObjective: objective)
        }
        var dots = battle.soldiers
            .filter { $0.team == Battle.enemyTeam && $0.isActive }
            .map { dot($0.id, $0.position, objective: false) }
        if let farm = objectivePoint { dots.append(dot(-1, farm, objective: true)) }
        set(\.radarDots, dots)
    }

    private func set<T: Equatable>(_ keyPath: ReferenceWritableKeyPath<GameSession, T>, _ value: T) {
        if self[keyPath: keyPath] != value { self[keyPath: keyPath] = value }
    }

    private func showToast(_ text: String, duration: Double = 2.5) {
        toast = text
        toastExpiry = battle.time + duration
    }

    /// Speaks through VoiceOver when it is running. Queued so callouts don't
    /// cut each other off, unless `queue` is false for urgent ones.
    private func announce(_ text: String, queue: Bool = true) {
        guard UIAccessibility.isVoiceOverRunning else { return }
        let message = NSAttributedString(string: text, attributes: [.accessibilitySpeechQueueAnnouncement: queue])
        UIAccessibility.post(notification: .announcement, argument: message)
    }

    // MARK: Game controller

    private struct PadState {
        var reload = false, radio = false, scan = false, pause = false, turnLeft = false, turnRight = false
    }

    private func readController(into input: inout PlayerInput, dt: Double) {
        guard let pad = GCController.current?.extendedGamepad else { return }
        let lx = Double(pad.leftThumbstick.xAxis.value), ly = Double(pad.leftThumbstick.yAxis.value)
        if abs(lx) > 0.15 || abs(ly) > 0.15 { input.move = Vector2(lx, ly) }
        let rx = Double(pad.rightThumbstick.xAxis.value)
        if abs(rx) > 0.15 { input.turn += rx * 2.6 * dt }
        input.fire = pad.rightTrigger.isPressed

        func pressed(_ now: Bool, _ was: inout Bool) -> Bool {
            defer { was = now }
            return now && !was
        }
        if pressed(pad.buttonX.isPressed, &self.pad.reload) { input.reload = true }
        if pressed(pad.buttonY.isPressed, &self.pad.radio) { input.useGadget = true }
        if pressed(pad.buttonB.isPressed, &self.pad.scan) { scan() }
        if pressed(pad.leftShoulder.isPressed, &self.pad.turnLeft) { snapTurn(degrees: -45) }
        if pressed(pad.rightShoulder.isPressed, &self.pad.turnRight) { snapTurn(degrees: 45) }
        if pressed(pad.buttonMenu.isPressed, &self.pad.pause), outcome == nil { isPaused.toggle() }
    }

    // MARK: 3D scene

    private func rk(_ v: Vector2, y: Float = 0) -> SIMD3<Float> { [Float(v.x), y, Float(-v.y)] }

    /// Yaw that turns an entity to face `heading` (clockwise from north).
    private func yaw(_ heading: Double) -> simd_quatf { simd_quatf(angle: Float(-heading), axis: [0, 1, 0]) }

    private func syncScene() {
        let p = battle.player
        camera.position = rk(p.position, y: 1.6)
        camera.orientation = yaw(battle.playerHeading)
        for s in battle.soldiers where s.team == Battle.enemyTeam && s.isActive {
            guard let e = enemyEntities[s.id] else { continue }
            e.position = rk(s.position)
            let d = p.position - s.position
            e.orientation = yaw(atan2(d.x, d.y))
            // Red marker over each enemy, scaled up with distance so it stays
            // visible from far away.
            if let marker = e.findEntity(named: "marker") {
                let scale = Float(max(1, d.length / 8))
                marker.scale = [scale, scale, scale]
                marker.position.y = 2.3 + 0.12 * scale
            }
        }
    }

    private func buildWorld() {
        camera.camera.fieldOfViewInDegrees = 70
        // The default view distance is 100 m, which cut off the far enemies and the farm.
        camera.camera.near = 0.05
        camera.camera.far = 600
        world.addChild(camera)
        arView.audioListener = camera

        // Weapon held low and to the right: short for submachine guns, long for rifles.
        let gunLength: Float = usesSMG ? 0.6 : 0.95
        let gun = ModelEntity(mesh: .generateBox(size: [0.07, 0.09, gunLength], cornerRadius: 0.01),
                              materials: [SimpleMaterial(color: UIColor(white: 0.15, alpha: 1), roughness: 0.6, isMetallic: true)])
        gun.position = [0.22, -0.24, -0.55]
        let stock = ModelEntity(mesh: .generateBox(size: [0.06, 0.12, 0.25], cornerRadius: 0.01),
                                materials: [SimpleMaterial(color: UIColor(red: 0.35, green: 0.2, blue: 0.1, alpha: 1), roughness: 0.8, isMetallic: false)])
        stock.position = [0, -0.03, 0.38]
        gun.addChild(stock)
        camera.addChild(gun)

        let sun = DirectionalLight()
        sun.light.intensity = mission.theme == .viaduct ? 1300 : 2200
        sun.light.color = UIColor(white: 0.9, alpha: 1)
        sun.look(at: .zero, from: [30, 60, 40], relativeTo: nil)
        world.addChild(sun)

        let size = Float(mission.halfExtent * 2 + 60)
        let ground = ModelEntity(mesh: .generatePlane(width: size, depth: size),
                                 materials: [groundMaterial()])
        // On the viaduct the "ground" is the river far below the deck.
        if mission.theme == .viaduct { ground.position.y = -14 }
        world.addChild(ground)

        for prop in mission.props { world.addChild(makeProp(prop)) }

        beacon.position = rk(mission.objectivePoint, y: 2)
        world.addChild(beacon)
    }

    private func groundMaterial() -> SimpleMaterial {
        switch mission.theme {
        case .farmland: mat(0.29, 0.32, 0.21)
        case .foundry: mat(0.24, 0.24, 0.25)
        case .viaduct: mat(0.14, 0.18, 0.20)
        }
    }

    /// Flare hanging over the target for a few seconds.
    private func flareLight(at pos: Vector2) {
        let flare = ModelEntity(mesh: .generateSphere(radius: 0.6), materials: [UnlitMaterial(color: .yellow)])
        flare.position = rk(pos, y: 18)
        world.addChild(flare)
        Task { [weak flare] in
            try? await Task.sleep(for: .seconds(4))
            flare?.removeFromParent()
        }
    }

    /// Drops the eastern span into the river.
    private func collapseSpan() {
        guard let span = world.findEntity(named: "eastSpan") else { return }
        Task { [weak span] in
            for step in 1...30 {
                try? await Task.sleep(for: .seconds(0.05))
                guard let span else { return }
                span.position.y -= 0.4 + Float(step) * 0.02
                span.orientation = span.orientation * simd_quatf(angle: 0.006, axis: [0, 0, 1])
            }
        }
    }

    private func mat(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat) -> SimpleMaterial {
        SimpleMaterial(color: UIColor(red: r, green: g, blue: b, alpha: 1), roughness: 1, isMetallic: false)
    }

    private func box(_ w: Float, _ h: Float, _ d: Float, _ m: SimpleMaterial, y: Float,
                     x: Float = 0, z: Float = 0) -> ModelEntity {
        let e = ModelEntity(mesh: .generateBox(size: [w, h, d]), materials: [m])
        e.position = [x, y, z]
        return e
    }

    private func makeProp(_ prop: Prop) -> Entity {
        let root = Entity()
        root.position = rk(prop.position)
        root.orientation = yaw(prop.rotation)
        let w = Float(prop.size.x), d = Float(prop.size.y)
        switch prop.kind {
        case .road:
            root.addChild(box(w, 0.02, d, mat(0.36, 0.30, 0.22), y: 0.01))
        case .farmhouse:
            root.addChild(box(w, 5, d, mat(0.78, 0.75, 0.68), y: 2.5))
            root.addChild(box(w + 0.8, 1.4, d + 0.8, mat(0.30, 0.20, 0.17), y: 5.7))
            root.addChild(box(1.2, 2.2, 0.1, mat(0.25, 0.17, 0.1), y: 1.1))
        case .barn:
            root.addChild(box(w, 6.5, d, mat(0.45, 0.16, 0.12), y: 3.25))
            root.addChild(box(w + 0.6, 1.2, d + 0.6, mat(0.22, 0.22, 0.22), y: 7.1))
        case .haystack:
            let hay = ModelEntity(mesh: .generateSphere(radius: w / 2), materials: [mat(0.72, 0.60, 0.30)])
            hay.scale = [1, 0.8, 1]
            hay.position.y = w * 0.35
            root.addChild(hay)
        case .fence:
            root.addChild(box(w, 0.12, 0.12, mat(0.40, 0.30, 0.20), y: 0.9))
            root.addChild(box(w, 0.12, 0.12, mat(0.40, 0.30, 0.20), y: 0.45))
            var x = -w / 2
            while x <= w / 2 {
                let post = box(0.15, 1.2, 0.15, mat(0.33, 0.24, 0.16), y: 0.6)
                post.position.x = x
                root.addChild(post)
                x += 3
            }
        case .tree:
            root.addChild(box(0.45, 3.2, 0.45, mat(0.28, 0.20, 0.13), y: 1.6))
            let canopy = ModelEntity(mesh: .generateSphere(radius: w / 2), materials: [mat(0.17, 0.25, 0.14)])
            canopy.position.y = 3.2 + w * 0.3
            root.addChild(canopy)
        case .cart:
            root.addChild(box(w, 0.9, d, mat(0.42, 0.31, 0.19), y: 0.8))
        case .rails:
            root.addChild(box(w, 0.06, d, mat(0.20, 0.19, 0.18), y: 0.03))
            root.addChild(box(0.1, 0.15, d, mat(0.36, 0.33, 0.30), y: 0.1, x: -0.7))
            root.addChild(box(0.1, 0.15, d, mat(0.36, 0.33, 0.30), y: 0.1, x: 0.7))
        case .boxcar:
            root.addChild(box(w, 3.2, d, mat(0.42, 0.20, 0.14), y: 1.9))
            root.addChild(box(w + 0.2, 0.3, d + 0.2, mat(0.15, 0.15, 0.15), y: 3.6))
            root.addChild(box(w - 0.2, 0.5, d + 0.4, mat(0.12, 0.12, 0.12), y: 0.25))
        case .crates:
            root.addChild(box(w, 1.4, d, mat(0.46, 0.34, 0.20), y: 0.7))
            root.addChild(box(w * 0.6, 1.1, d * 0.6, mat(0.40, 0.30, 0.18), y: 1.95))
        case .foundry:
            root.addChild(box(w, 14, d, mat(0.30, 0.24, 0.21), y: 7))
            root.addChild(box(w + 1, 1.2, d + 1, mat(0.14, 0.14, 0.15), y: 14.6))
            root.addChild(box(8, 7, 0.3, mat(0.05, 0.05, 0.05), y: 3.5, x: 0, z: d / 2 + 0.1))
        case .chimney:
            root.addChild(box(w * 0.6, 28, d * 0.6, mat(0.28, 0.21, 0.18), y: 14))
        case .deck, .eastSpan:
            root.addChild(box(w, 1.2, d, mat(0.30, 0.27, 0.24), y: -0.6))
            root.addChild(box(w, 6, 2, mat(0.22, 0.20, 0.19), y: -4.2))   // underside beam
            if prop.kind == .eastSpan { root.name = "eastSpan" }
        case .girder:
            root.addChild(box(w, 0.3, d, mat(0.33, 0.20, 0.14), y: 3.4))
            root.addChild(box(w, 0.3, d, mat(0.33, 0.20, 0.14), y: 1.0))
            var x = -w / 2
            while x <= w / 2 {
                root.addChild(box(0.35, 3.6, d, mat(0.30, 0.18, 0.13), y: 1.8, x: x))
                x += 6
            }
        case .wreck:
            root.addChild(box(w, 1.6, d, mat(0.16, 0.15, 0.14), y: 1.0))
            root.addChild(box(w * 0.35, 1.2, d * 0.95, mat(0.13, 0.12, 0.12), y: 2.3, x: w * 0.3))
        case .sandbags:
            root.addChild(box(w, 0.9, d, mat(0.55, 0.48, 0.34), y: 0.45))
        }
        return root
    }

    private func makeSoldierEntity() -> Entity {
        let root = Entity()
        let uniform = mat(0.36, 0.38, 0.34)
        let body = box(0.5, 0.7, 0.3, uniform, y: 1.15)
        let legs = box(0.42, 0.8, 0.26, mat(0.30, 0.31, 0.28), y: 0.4)
        let head = ModelEntity(mesh: .generateSphere(radius: 0.13), materials: [mat(0.80, 0.65, 0.55)])
        head.position.y = 1.65
        let helmet = ModelEntity(mesh: .generateSphere(radius: 0.16), materials: [mat(0.25, 0.27, 0.24)])
        helmet.position.y = 1.72
        helmet.scale = [1, 0.6, 1]
        let rifle = box(0.06, 0.06, 0.9, mat(0.30, 0.20, 0.12), y: 1.2)
        rifle.position.x = 0.22
        rifle.position.z = -0.3
        body.name = "body"
        let marker = ModelEntity(mesh: .generateSphere(radius: 0.15), materials: [UnlitMaterial(color: .red)])
        marker.name = "marker"
        marker.position.y = 2.4
        root.addChild(marker)
        for part in [body, legs, head, helmet, rifle] { root.addChild(part) }
        return root
    }

    private func flashHit(_ e: Entity) {
        guard let body = e.findEntity(named: "body") as? ModelEntity else { return }
        let normal = body.model?.materials
        body.model?.materials = [UnlitMaterial(color: .red)]
        Task { [weak body] in
            try? await Task.sleep(for: .seconds(0.12))
            if let normal { body?.model?.materials = normal }
        }
    }

    private func knockDown(_ e: Entity) {
        e.findEntity(named: "marker")?.removeFromParent()
        e.orientation = e.orientation * simd_quatf(angle: -.pi / 2, axis: [1, 0, 0])
        e.position.y = 0.15
    }

    private func muzzleFlash(on e: Entity) {
        let flash = ModelEntity(mesh: .generateSphere(radius: 0.12), materials: [UnlitMaterial(color: .yellow)])
        flash.position = [0.22, 1.25, -0.8]
        e.addChild(flash)
        Task { [weak flash] in
            try? await Task.sleep(for: .seconds(0.06))
            flash?.removeFromParent()
        }
    }

    private func explosionFlash(at pos: Vector2, radius: Float) {
        let ball = ModelEntity(mesh: .generateSphere(radius: 1), materials: [UnlitMaterial(color: .orange)])
        ball.position = rk(pos, y: 1)
        ball.scale = [0.5, 0.5, 0.5]
        world.addChild(ball)
        Task { [weak ball] in
            for step in 1...8 {
                try? await Task.sleep(for: .seconds(0.04))
                let s = radius * 0.5 * Float(step) / 8
                ball?.scale = [s, s * 0.7, s]
            }
            ball?.removeFromParent()
        }
    }

    private func playOneShot(_ name: String, at pos: Vector2, gain: Double, height: Float = 1, lifetime: Double = 3) {
        let e = Entity()
        e.position = rk(pos, y: height)
        world.addChild(e)
        sounds.play(name, on: e, gain: gain)
        Task { [weak e] in
            try? await Task.sleep(for: .seconds(lifetime))
            e?.removeFromParent()
        }
    }
}

private final class DisplayLinkProxy: NSObject {
    let onTick: (CADisplayLink) -> Void
    init(_ onTick: @escaping (CADisplayLink) -> Void) { self.onTick = onTick }
    @objc func tick(_ link: CADisplayLink) { onTick(link) }
}
