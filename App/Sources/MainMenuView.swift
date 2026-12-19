import EnlistedCore
import SwiftUI
import UIKit

struct MainMenuView: View {
    @Environment(MusicPlayer.self) private var music
    @AppStorage("playMode") private var playMode = ""
    @State private var askMode = false

    var body: some View {
        NavigationStack {
            HStack(spacing: 32) {
                if let logo = UIImage(named: "menu_logo.png") {
                    Image(uiImage: logo)
                        .resizable()
                        .scaledToFit()
                        .accessibilityHidden(true)
                }

                VStack(alignment: .leading, spacing: 16) {
                    Text("Echoes of the Enlisted")
                        .font(.largeTitle.bold())
                        .accessibilityAddTraits(.isHeader)

                    Text("Four soldiers. One bridge. Autumn 1944.")
                        .font(.headline)
                        .foregroundStyle(.secondary)

                    ForEach(1...3, id: \.self) { act in
                        let m = Mission.act(act, as: .artie)
                        NavigationLink(m.title) { SoldierSelectView(act: act) }
                            .menuButton()
                            .accessibilityHint(m.location)
                    }
                    NavigationLink("Credits") { CreditsView() }
                        .menuButton()
                    Button {
                        askMode = true
                    } label: {
                        Text("Play mode: \(playMode == "screenReaderGestures" ? "Screen reader, gestures" : playMode == "screenReader" ? "Screen reader, buttons" : playMode == "visual" ? "Visual" : "Not set")")
                            .menuButtonLabel()
                    }
                    .accessibilityHint("Choose between visual mode and screen reader mode.")

                    Toggle("Music", isOn: Binding(
                        get: { !music.isMuted },
                        set: { music.isMuted = !$0 }))
                        .frame(maxWidth: 320)
                }
            }
            .padding(32)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color.black)
            .onAppear { if playMode.isEmpty { askMode = true } }
            .fullScreenCover(isPresented: $askMode) {
                PlayModePicker { choice in
                    playMode = choice
                    askMode = false
                }
            }
        }
    }
}

/// Asked on first launch, and from the main menu any time.
struct PlayModePicker: View {
    let onChoose: (String) -> Void

    var body: some View {
        let screenReaderFirst = UIAccessibility.isVoiceOverRunning
        VStack(alignment: .leading, spacing: 16) {
            Text("How will you play?")
                .font(.largeTitle.bold())
                .accessibilityAddTraits(.isHeader)
            Text("You can change this later from the main menu.")
                .foregroundStyle(.secondary)

            if screenReaderFirst {
                gesturesButton; screenReaderButton; visualButton
            } else {
                visualButton; gesturesButton; screenReaderButton
            }
        }
        .padding(32)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .background(Color.black)
        .foregroundStyle(.white)
    }

    private var visualButton: some View {
        Button { onChoose("visual") } label: {
            VStack(alignment: .leading, spacing: 4) {
                Text("Visual mode").font(.title2.weight(.semibold))
                Text("Touch controls, a radar showing enemies, and a zoom button.").font(.subheadline)
            }
            .modeCard()
        }
        .accessibilityLabel("Visual mode")
        .accessibilityHint("Touch controls, a radar showing enemies, and a zoom button.")
    }

    private var gesturesButton: some View {
        Button { onChoose("screenReaderGestures") } label: {
            VStack(alignment: .leading, spacing: 4) {
                Text("Screen reader mode, gestures").font(.title2.weight(.semibold))
                Text("Swipe up to walk, swipe left or right to turn, tap to fire, two-finger double tap to scan. Uses VoiceOver direct touch.").font(.subheadline)
            }
            .modeCard()
        }
        .accessibilityLabel("Screen reader mode, gestures")
        .accessibilityHint("Swipe up to walk, swipe left or right to turn, tap to fire, two-finger double tap to scan. Uses VoiceOver direct touch.")
    }

    private var screenReaderButton: some View {
        Button { onChoose("screenReader") } label: {
            VStack(alignment: .leading, spacing: 4) {
                Text("Screen reader mode, buttons").font(.title2.weight(.semibold))
                Text("A grid of buttons for walking, turning and aiming, and spoken callouts for VoiceOver.").font(.subheadline)
            }
            .modeCard()
        }
        .accessibilityLabel("Screen reader mode, buttons")
        .accessibilityHint("A grid of buttons for walking, turning and aiming, and spoken callouts for VoiceOver.")
    }
}

/// Pick which of the four soldiers to play an act as.
struct SoldierSelectView: View {
    let act: Int

    var body: some View {
        let base = Mission.act(act, as: .artie)
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Text(base.title)
                    .font(.largeTitle.bold())
                    .accessibilityAddTraits(.isHeader)
                Text(base.location).font(.headline)
                Text("Choose your soldier.").foregroundStyle(.secondary)
                ForEach(PlayableCharacter.roster) { c in
                    NavigationLink {
                        MissionBriefingView(mission: .act(act, as: c))
                    } label: {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(c.fullTitle).font(.title3.weight(.semibold))
                            Text("\(c.role), \(c.faction.armyName). \(c.weapon.name) and \(c.gadget.displayName).")
                                .font(.subheadline)
                        }
                        .padding(14)
                        .frame(maxWidth: 620, alignment: .leading)
                        .background(.white.opacity(0.12), in: RoundedRectangle(cornerRadius: 12))
                    }
                    .accessibilityElement(children: .combine)
                }
            }
            .padding(32)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .background(Color.black)
    }
}

struct MissionBriefingView: View {
    @Environment(MusicPlayer.self) private var music
    @State private var playing = false
    let mission: Mission

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Text(mission.title)
                    .font(.largeTitle.bold())
                    .accessibilityAddTraits(.isHeader)
                Text(mission.location)
                    .font(.headline)
                Text("\(mission.character.fullTitle), \(mission.character.role), \(mission.character.faction.armyName).")
                Text(mission.briefing)

                Button {
                    UISounds.play("menu_confirmation_001")
                    playing = true
                } label: {
                    Text("Begin mission")
                        .font(.title2.weight(.semibold))
                        .padding(.vertical, 12)
                        .padding(.horizontal, 24)
                        .background(.white.opacity(0.15), in: RoundedRectangle(cornerRadius: 10))
                }
                .padding(.top, 8)

                Text("Headphones recommended: every sound comes from where it happens.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            .padding(32)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .background(Color.black)
        .fullScreenCover(isPresented: $playing) {
            GameScreen(mission: mission) { playing = false }
                .environment(music)
        }
    }
}

struct CreditsView: View {
    private var credits: String {
        guard let url = Bundle.main.url(forResource: "CREDITS", withExtension: "txt"),
              let text = try? String(contentsOf: url, encoding: .utf8) else { return "" }
        return text
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Text("Credits")
                    .font(.largeTitle.bold())
                    .accessibilityAddTraits(.isHeader)
                Text("Created by Sebastian and Leo.")
                Text(credits)
                    .font(.body.monospaced())
            }
            .padding(32)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .background(Color.black)
    }
}

private extension View {
    func modeCard() -> some View {
        self
            .padding(16)
            .frame(maxWidth: 560, alignment: .leading)
            .background(.white.opacity(0.12), in: RoundedRectangle(cornerRadius: 12))
    }

    func menuButtonLabel() -> some View {
        self
            .font(.title2.weight(.semibold))
            .padding(.vertical, 12)
            .padding(.horizontal, 20)
            .frame(maxWidth: 320, alignment: .leading)
            .background(.white.opacity(0.12), in: RoundedRectangle(cornerRadius: 10))
    }

    func menuButton() -> some View {
        self
            .font(.title2.weight(.semibold))
            .padding(.vertical, 12)
            .padding(.horizontal, 20)
            .frame(maxWidth: 320, alignment: .leading)
            .background(.white.opacity(0.12), in: RoundedRectangle(cornerRadius: 10))
    }
}
