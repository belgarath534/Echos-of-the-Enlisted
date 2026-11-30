import EnlistedCore
import RealityKit
import SwiftUI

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

            ControlsLayer(session: session)
            HUDLayer(session: session)

            if session.isPaused, session.outcome == nil {
                PauseOverlay(session: session, onExit: onExit)
            }
            if let outcome = session.outcome {
                OutcomeOverlay(outcome: outcome, text: session.outcomeText,
                               onRetry: session.restart, onExit: onExit)
            }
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
                        if let lastX { session.pendingTurn += Double(x - lastX) * 0.008 }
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
                SmallButton(title: session.radioCooldown > 0 ? "Radio \(session.radioCooldown)" : "Radio",
                            systemImage: "antenna.radiowaves.left.and.right",
                            hint: "Calls in a mortar strike on your target.",
                            disabled: session.radioCooldown > 0, action: session.useRadio)
                SmallButton(title: "Reload", systemImage: "arrow.clockwise",
                            hint: nil, disabled: session.isReloading, action: session.reload)
                SmallButton(title: "Scan", systemImage: "dot.radiowaves.up.forward",
                            hint: "Says where enemies are.", disabled: false, action: session.scan)
            }
            FireButton(session: session)
        }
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

private struct PauseOverlay: View {
    let session: GameSession
    let onExit: () -> Void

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
                Text("Controls: left side walks, right side turns. Fire, Reload, Radio and Scan are on the right. With VoiceOver, two-finger double tap scans and the scrub gesture pauses. Game controllers work too.")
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
