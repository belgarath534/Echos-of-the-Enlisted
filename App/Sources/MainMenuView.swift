import EnlistedCore
import SwiftUI
import UIKit

struct MainMenuView: View {
    @Environment(MusicPlayer.self) private var music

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

                    NavigationLink("Play Act I: The Approach") { ActOneBriefingView() }
                        .menuButton()
                    NavigationLink("Credits") { CreditsView() }
                        .menuButton()

                    Toggle("Music", isOn: Binding(
                        get: { !music.isMuted },
                        set: { music.isMuted = !$0 }))
                        .frame(maxWidth: 320)
                }
            }
            .padding(32)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color.black)
        }
    }
}

struct ActOneBriefingView: View {
    @Environment(MusicPlayer.self) private var music
    @State private var playing = false
    private let mission = Mission.actOneArtie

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
    func menuButton() -> some View {
        self
            .font(.title2.weight(.semibold))
            .padding(.vertical, 12)
            .padding(.horizontal, 20)
            .frame(maxWidth: 320, alignment: .leading)
            .background(.white.opacity(0.12), in: RoundedRectangle(cornerRadius: 10))
    }
}
