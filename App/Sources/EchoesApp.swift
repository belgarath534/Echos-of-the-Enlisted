import SwiftUI

@main
struct EchoesApp: App {
    @State private var music = MusicPlayer()

    var body: some Scene {
        WindowGroup {
            MainMenuView()
                .environment(music)
                .preferredColorScheme(.dark)
                .onAppear { music.play("five_armies") }
        }
    }
}
