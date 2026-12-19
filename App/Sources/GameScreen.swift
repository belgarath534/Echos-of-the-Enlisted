import EnlistedCore
import RealityKit
import SwiftUI
import UIKit

/// Full-screen mission. Creates the session once (it owns the 3D view).
struct GameScreen: View {
    let mission: Mission
    let onExit: () -> Void
    @Environment(MusicPlayer.self) private var music
    @State private var session: GameSession?

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            if let session {
                MissionView(session: session, onExit: onExit)
            }
        }
        .onAppear {
            if session == nil { session = GameSession(mission: mission) }
            session?.start()
            music.play(mission.musicTrack, volume: 0.3)
        }
        .onDisappear {
            session?.stop()
            music.play("five_armies")
        }
        .statusBarHidden()
        .persistentSystemOverlays(.hidden)
    }
}

private struct MissionView: View {
    @Bindable var session: GameSession
    let onExit: () -> Void
    @AppStorage("playMode") private var playMode = ""
    @State private var voiceOverOn = UIAccessibility.isVoiceOverRunning

    /// The player's choice ("visual" or "screenReader"); until they have
    /// chosen, follow whether VoiceOver is running.
    private var screenReaderControls: Bool { playMode.isEmpty ? voiceOverOn : playMode.hasPrefix("screenReader") }
    private var gestureControls: Bool { playMode == "screenReaderGestures" }

    var body: some View {
        ZStack {
            BattlefieldView(arView: session.arView)
                .ignoresSafeArea()
                .accessibilityHidden(true)

            Color.red.opacity(session.damageFlash)
                .ignoresSafeArea()
                .allowsHitTesting(false)
                .accessibilityHidden(true)

            if session.aimLocked {
                Image(systemName: "plus")
                    .font(.system(size: 28, weight: .bold))
                    .foregroundStyle(.red)
                    .accessibilityHidden(true)
            } else {
                Image(systemName: "plus")
                    .font(.system(size: 22, weight: .light))
                    .foregroundStyle(.white.opacity(0.6))
                    .accessibilityHidden(true)
            }

            if gestureControls {
                GesturePad(session: session)
                    .ignoresSafeArea()
            } else if screenReaderControls {
                ScreenReaderControls(session: session)
            } else {
                ControlsLayer(session: session)
            }
            HUDLayer(session: session)
                .allowsHitTesting(!gestureControls)
                .accessibilityHidden(gestureControls)

            RadarView(dots: session.radarDots)
                .frame(width: 110, height: 110)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .padding(.top, 96)
                .padding(.leading, 20)
                .allowsHitTesting(false)
                .accessibilityHidden(true)

            if session.isPaused, session.outcome == nil {
                PauseOverlay(session: session, onExit: onExit)
            }
            if let outcome = session.outcome {
                OutcomeOverlay(outcome: outcome, text: session.outcomeText,
                               onRetry: session.restart, onExit: onExit)
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: UIAccessibility.voiceOverStatusDidChangeNotification)) { _ in
            voiceOverOn = UIAccessibility.isVoiceOverRunning
        }
        .accessibilityAction(.magicTap) { session.scan() }
        .accessibilityAction(.escape) { if session.outcome == nil { session.isPaused = true } }
    }
}

private struct BattlefieldView: UIViewRepresentable {
    let arView: ARView
    func makeUIView(context: Context) -> ARView { arView }
    func updateUIView(_ uiView: ARView, context: Context) {}
}

// MARK: Gesture controls

/// One full-screen VoiceOver direct-touch area: swipes and taps anywhere.
private struct GesturePad: UIViewRepresentable {
    let session: GameSession

    func makeCoordinator() -> Coordinator { Coordinator(session: session) }

    func makeUIView(context: Context) -> UIView {
        let view = UIView()
        view.backgroundColor = .clear
        view.isMultipleTouchEnabled = true
        view.isAccessibilityElement = true
        view.accessibilityLabel = "Gesture area"
        view.accessibilityHint = GameSession.gestureHelp
        view.accessibilityTraits = [.allowsDirectInteraction]
        if #available(iOS 17.0, *) {
            view.accessibilityDirectTouchOptions = [.silentOnTouch]
        }
        let c = context.coordinator

        func swipe(_ direction: UISwipeGestureRecognizer.Direction, fingers: Int, _ action: Selector) {
            let g = UISwipeGestureRecognizer(target: c, action: action)
            g.direction = direction
            g.numberOfTouchesRequired = fingers
            view.addGestureRecognizer(g)
        }
        swipe(.up, fingers: 1, #selector(Coordinator.walk))
        swipe(.down, fingers: 1, #selector(Coordinator.stop))
        swipe(.left, fingers: 1, #selector(Coordinator.turnLeft))
        swipe(.right, fingers: 1, #selector(Coordinator.turnRight))
        swipe(.down, fingers: 2, #selector(Coordinator.faceEnemy))
        swipe(.up, fingers: 2, #selector(Coordinator.walkToObjective))
        swipe(.left, fingers: 2, #selector(Coordinator.gadget))
        swipe(.right, fingers: 2, #selector(Coordinator.reload))

        let hold = UILongPressGestureRecognizer(target: c, action: #selector(Coordinator.hold(_:)))
        hold.minimumPressDuration = 1.0
        view.addGestureRecognizer(hold)

        let tap = UITapGestureRecognizer(target: c, action: #selector(Coordinator.fire))
        tap.numberOfTouchesRequired = 1
        tap.require(toFail: hold)
        view.addGestureRecognizer(tap)

        let scan = UITapGestureRecognizer(target: c, action: #selector(Coordinator.scan))
        scan.numberOfTouchesRequired = 2
        scan.numberOfTapsRequired = 2
        view.addGestureRecognizer(scan)

        // Put VoiceOver focus on the gesture area as soon as the mission starts.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) {
            UIAccessibility.post(notification: .screenChanged, argument: view)
        }
        return view
    }

    func updateUIView(_ uiView: UIView, context: Context) {
        context.coordinator.session = session
    }

    @MainActor
    final class Coordinator: NSObject {
        var session: GameSession
        init(session: GameSession) { self.session = session }

        @objc func walk() { session.startWalking() }
        @objc func stop() { session.stopOrStepBack() }
        @objc func turnLeft() { session.snapTurn(degrees: -45) }
        @objc func turnRight() { session.snapTurn(degrees: 45) }
        @objc func faceEnemy() { session.faceNearestEnemy() }
        @objc func walkToObjective() { session.toggleAutoWalk() }
        @objc func gadget() { session.useGadget() }
        @objc func reload() { session.reload() }
        @objc func fire() { session.fireBurst() }
        @objc func scan() { session.scan() }
        @objc func hold(_ g: UILongPressGestureRecognizer) {
            if g.state == .began { session.pause() }
        }
    }
}

// MARK: Screen-reader controls

/// Plain buttons for VoiceOver (and Switch Control) users: no direct-touch
/// area, no drag stick. Walking happens in steps or by auto-walking toward the
/// objective; turning snaps; "Face nearest enemy" lines up the aim.
private struct ScreenReaderControls: View {
    let session: GameSession
    private let columns = Array(repeating: GridItem(.flexible(), spacing: 10), count: 4)

    var body: some View {
        VStack {
            Spacer()
            LazyVGrid(columns: columns, spacing: 10) {
                ReaderButton("Scan", hint: "Says where enemies are and which way you are facing.", action: session.scan)
                ReaderButton("Face nearest enemy", hint: "Turns you toward the closest enemy.", action: session.faceNearestEnemy)
                ReaderButton("Fire", value: session.aimLocked ? "Target locked" : "No target",
                             hint: "Fires a short burst at what you are facing.", action: session.fireBurst)
                ReaderButton("Reload", disabled: session.isReloading, action: session.reload)

                ReaderButton("Walk forward", hint: "One step of three meters.", action: session.stepForward)
                ReaderButton(session.autoWalking ? "Stop walking" : "Walk to objective",
                             hint: "Walks toward the objective. Stops when enemies spot you.",
                             action: session.toggleAutoWalk)
                ReaderButton("Face objective", hint: "Turns you toward the objective.", action: session.faceObjective)
                ReaderButton(session.gadget.shortName,
                             value: session.gadgetCooldown > 0 ? "Recharging, \(session.gadgetCooldown) seconds" : "Ready",
                             hint: session.gadget.usageHint,
                             disabled: session.gadgetCooldown > 0, action: session.useGadget)

                ReaderButton("Turn left", hint: "Turns 45 degrees.") { session.snapTurn(degrees: -45) }
                ReaderButton("Turn right", hint: "Turns 45 degrees.") { session.snapTurn(degrees: 45) }
                ReaderButton("Step back", hint: "One step of three meters backward.", action: session.stepBack)
                ReaderButton("Auto fire", value: session.autoFire ? "On" : "Off",
                             hint: "When on, you shoot by yourself whenever you are facing an enemy, and reload when empty.",
                             action: session.toggleAutoFire)
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 12)
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Controls")
    }
}

private struct ReaderButton: View {
    let title: String
    var value: String?
    var hint: String?
    var disabled = false
    let action: () -> Void

    init(_ title: String, value: String? = nil, hint: String? = nil, disabled: Bool = false,
         action: @escaping () -> Void) {
        self.title = title
        self.value = value
        self.hint = hint
        self.disabled = disabled
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.subheadline.weight(.semibold))
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity, minHeight: 52)
                .background(.black.opacity(0.6), in: RoundedRectangle(cornerRadius: 10))
                .overlay(RoundedRectangle(cornerRadius: 10).stroke(.white.opacity(0.5), lineWidth: 1.5))
                .foregroundStyle(disabled ? .white.opacity(0.4) : .white)
        }
        .disabled(disabled)
        .accessibilityLabel(title)
        .accessibilityValue(value ?? "")
        .accessibilityHint(hint ?? "")
    }
}

// MARK: Controls

private struct ControlsLayer: View {
    let session: GameSession

    var body: some View {
        ZStack(alignment: .bottomTrailing) {
            GeometryReader { geo in
                HStack(spacing: 0) {
                    MovePad(session: session)
                        .frame(width: geo.size.width * 0.42)
                    TurnPad(session: session)
                }
            }
            .accessibilityElement()
            .accessibilityLabel("Battlefield")
            .accessibilityHint("Direct touch. Drag on the left half to walk, drag on the right half to turn. Two-finger double tap to scan for enemies.")
            .accessibilityAddTraits(.allowsDirectInteraction)
            .accessibilityAction(named: "Scan") { session.scan() }
            .accessibilityAction(named: "Turn left") { session.snapTurn(degrees: -45) }
            .accessibilityAction(named: "Turn right") { session.snapTurn(degrees: 45) }

            ActionButtons(session: session)
                .padding(.trailing, 24)
                .padding(.bottom, 20)
        }
        .ignoresSafeArea(edges: .bottom)
    }
}

private struct MovePad: View {
    let session: GameSession
    @State private var origin: CGPoint?
    @State private var knob: CGSize = .zero
    private let radius: CGFloat = 60

    var body: some View {
        ZStack {
            Color.clear.contentShape(Rectangle())
            if let origin {
                Circle().stroke(.white.opacity(0.5), lineWidth: 2)
                    .frame(width: radius * 2, height: radius * 2)
                    .position(origin)
                Circle().fill(.white.opacity(0.5))
                    .frame(width: 50, height: 50)
                    .position(x: origin.x + knob.width, y: origin.y + knob.height)
            } else {
                Text("Move")
                    .font(.caption.bold())
                    .foregroundStyle(.white.opacity(0.5))
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
                    .padding(28)
            }
        }
        .gesture(
            DragGesture(minimumDistance: 0)
                .onChanged { v in
                    if origin == nil { origin = v.startLocation }
                    var dx = v.translation.width, dy = v.translation.height
                    let len = (dx * dx + dy * dy).squareRoot()
                    if len > radius { dx *= radius / len; dy *= radius / len }
                    knob = CGSize(width: dx, height: dy)
                    session.stick = Vector2(Double(dx / radius), Double(-dy / radius))
                }
                .onEnded { _ in
                    origin = nil
                    knob = .zero
                    session.stick = .zero
                })
    }
}

private struct TurnPad: View {
    let session: GameSession
    @State private var lastX: CGFloat?

    var body: some View {
        Color.clear.contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { v in
                        let x = v.location.x
                        if let lastX { session.pendingTurn += Double(x - lastX) * 0.008 * session.turnScale }
                        lastX = x
                    }
                    .onEnded { _ in lastX = nil })
    }
}

private struct ActionButtons: View {
    let session: GameSession

    var body: some View {
        HStack(alignment: .bottom, spacing: 14) {
            VStack(spacing: 12) {
                SmallButton(title: session.gadgetCooldown > 0
                                ? "\(session.gadget.shortName) \(session.gadgetCooldown)" : session.gadget.shortName,
                            systemImage: gadgetIcon(session.gadget),
                            hint: session.gadget.usageHint,
                            disabled: session.gadgetCooldown > 0, action: session.useGadget)
                SmallButton(title: "Reload", systemImage: "arrow.clockwise",
                            hint: nil, disabled: session.isReloading, action: session.reload)
                SmallButton(title: "Scan", systemImage: "dot.radiowaves.up.forward",
                            hint: "Says where enemies are.", disabled: false, action: session.scan)
                SmallButton(title: session.zoomButtonTitle, systemImage: "scope",
                            hint: "Zooms the view in to see farther.", disabled: false, action: session.cycleZoom)
            }
            FireButton(session: session)
        }
    }
}

private func gadgetIcon(_ gadget: Gadget) -> String {
    switch gadget {
    case .radio: "antenna.radiowaves.left.and.right"
    case .demolitionKit: "flame"
    case .flareGun: "sparkle"
    case .traumaKit: "cross.case.fill"
    }
}

private struct SmallButton: View {
    let title: String
    let systemImage: String
    let hint: String?
    let disabled: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Label(title, systemImage: systemImage)
                .font(.subheadline.bold())
                .frame(width: 120, height: 40)
                .background(.black.opacity(0.45), in: Capsule())
                .foregroundStyle(disabled ? .white.opacity(0.4) : .white)
        }
        .disabled(disabled)
        .accessibilityHint(hint ?? "")
    }
}

private struct FireButton: View {
    let session: GameSession
    @State private var pressed = false

    var body: some View {
        Text("FIRE")
            .font(.title3.weight(.heavy))
            .foregroundStyle(.white)
            .frame(width: 104, height: 104)
            .background(Circle().fill(session.aimLocked ? Color.red.opacity(0.75) : Color.black.opacity(0.45)))
            .overlay(Circle().stroke(.white.opacity(pressed ? 0.9 : 0.4), lineWidth: 3))
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { _ in
                        pressed = true
                        session.fireHeld = true
                    }
                    .onEnded { _ in
                        pressed = false
                        session.fireHeld = false
                    })
            .accessibilityElement()
            .accessibilityLabel("Fire")
            .accessibilityValue(session.aimLocked ? "Target locked" : "No target")
            .accessibilityHint("Fires a short burst.")
            .accessibilityAddTraits(.isButton)
            .accessibilityAction { session.fireBurst() }
    }
}

// MARK: HUD

private struct HUDLayer: View {
    let session: GameSession

    var body: some View {
        VStack {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(session.objective)
                        .font(.subheadline.bold())
                    Text(session.enemiesRemaining == 1 ? "1 enemy left" : "\(session.enemiesRemaining) enemies left")
                        .font(.caption)
                }
                .padding(10)
                .background(.black.opacity(0.45), in: RoundedRectangle(cornerRadius: 8))
                .frame(maxWidth: 340, alignment: .leading)
                .accessibilityElement(children: .combine)

                Spacer()

                Button {
                    session.isPaused = true
                } label: {
                    Image(systemName: "pause.fill")
                        .font(.title3)
                        .frame(width: 44, height: 44)
                        .background(.black.opacity(0.45), in: Circle())
                }
                .accessibilityLabel("Pause")

                Spacer()

                VStack(alignment: .trailing, spacing: 4) {
                    Text("Health \(session.health)")
                        .font(.subheadline.bold())
                        .foregroundStyle(session.health <= 25 ? .red : .white)
                    Text(session.isReloading ? "Reloading…" : "\(session.rounds) / \(session.reserve)")
                        .font(.title3.monospacedDigit().bold())
                        .accessibilityLabel(session.isReloading
                            ? "Reloading"
                            : "Ammo \(session.rounds), \(session.reserve) in reserve")
                }
                .padding(10)
                .background(.black.opacity(0.45), in: RoundedRectangle(cornerRadius: 8))
                .accessibilityElement(children: .combine)
            }
            .foregroundStyle(.white)

            if let toast = session.toast {
                Text(toast)
                    .font(.headline)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 8)
                    .background(.black.opacity(0.55), in: Capsule())
                    .foregroundStyle(.white)
                    .padding(.top, 8)
                    .frame(maxWidth: 520)
                    .accessibilityHidden(true)  // already announced
            }
            Spacer()
        }
        .padding(.horizontal, 20)
        .padding(.top, 12)
    }
}

/// Top-down radar: you are the triangle in the middle, up is straight ahead.
private struct RadarView: View {
    let dots: [RadarDot]

    var body: some View {
        GeometryReader { geo in
            let r = min(geo.size.width, geo.size.height) / 2
            ZStack {
                Circle().fill(.black.opacity(0.5))
                Circle().stroke(.white.opacity(0.4), lineWidth: 1.5)
                Circle().stroke(.white.opacity(0.2), lineWidth: 1).scaleEffect(0.5)
                Image(systemName: "triangle.fill")
                    .font(.system(size: 10))
                    .foregroundStyle(.white)
                ForEach(dots) { dot in
                    Group {
                        if dot.isObjective {
                            Image(systemName: "house.fill").font(.system(size: 12)).foregroundStyle(.white)
                        } else {
                            Circle().fill(.red).frame(width: 8, height: 8)
                        }
                    }
                    .offset(x: dot.x * (r - 8), y: dot.y * (r - 8))
                }
            }
        }
    }
}

private struct PauseOverlay: View {
    let session: GameSession
    let onExit: () -> Void
    @AppStorage("playMode") private var playMode = ""

    var body: some View {
        ZStack {
            Color.black.opacity(0.7).ignoresSafeArea()
            VStack(spacing: 16) {
                Text("Paused")
                    .font(.largeTitle.bold())
                    .accessibilityAddTraits(.isHeader)
                OverlayButton(title: "Resume") { session.isPaused = false }
                OverlayButton(title: "Restart mission") { session.restart() }
                OverlayButton(title: "Quit to main menu", action: onExit)
                Toggle("Auto fire", isOn: Binding(get: { session.autoFire }, set: { _ in session.toggleAutoFire() }))
                    .frame(width: 280)
                    .accessibilityHint("Shoots by itself whenever you are facing an enemy, and reloads when empty.")
                Toggle("Screen reader mode", isOn: Binding(
                    get: { playMode.hasPrefix("screenReader") },
                    set: { playMode = $0 ? "screenReaderGestures" : "visual" }))
                    .frame(width: 280)
                    .accessibilityHint("Spoken callouts with gesture or button controls. Off is visual mode with touch controls, radar and zoom.")
                if playMode.hasPrefix("screenReader") {
                    Toggle("Gesture controls", isOn: Binding(
                        get: { playMode == "screenReaderGestures" },
                        set: { playMode = $0 ? "screenReaderGestures" : "screenReader" }))
                        .frame(width: 280)
                        .accessibilityHint("On: swipe and tap anywhere on the screen. Off: a grid of buttons.")
                    Text(GameSession.gestureHelp)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: 560)
                }
                Text("Visual mode: left side walks, right side turns, buttons on the right. The radar at top left shows enemies as red dots and the objective as a house; Zoom magnifies the view. Screen reader mode uses buttons for everything, and a two-finger double tap scans. Game controllers work too.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 520)
            }
            .foregroundStyle(.white)
        }
        .accessibilityAddTraits(.isModal)
        .accessibilityAction(.escape) { session.isPaused = false }
    }
}

private struct OutcomeOverlay: View {
    let outcome: BattleOutcome
    let text: String
    let onRetry: () -> Void
    let onExit: () -> Void

    var body: some View {
        ZStack {
            Color.black.opacity(0.75).ignoresSafeArea()
            VStack(spacing: 16) {
                Text(outcome == .victory ? "Mission complete" : "Mission failed")
                    .font(.largeTitle.bold())
                    .accessibilityAddTraits(.isHeader)
                Text(text)
                    .font(.headline)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 520)
                OverlayButton(title: outcome == .victory ? "Play again" : "Try again", action: onRetry)
                OverlayButton(title: "Main menu", action: onExit)
            }
            .foregroundStyle(.white)
        }
        .accessibilityAddTraits(.isModal)
    }
}

private struct OverlayButton: View {
    let title: String
    let action: () -> Void

    var body: some View {
        Button {
            UISounds.play("menu_select_001")
            action()
        } label: {
            Text(title)
                .font(.title3.weight(.semibold))
                .frame(width: 280, height: 48)
                .background(.white.opacity(0.15), in: RoundedRectangle(cornerRadius: 10))
        }
    }
}
