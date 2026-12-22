import SwiftUI

@main
struct HeartsTrackerApp: App {
    @State private var scorebook = Scorebook(folder: .forThisLaunch())
    @State private var navigator = Navigator()

    var body: some Scene {
        WindowGroup {
            GamesView()
                .modifier(ScreenStaysOnWhileScoring())
                .environment(scorebook)
                .environment(navigator)
                .tint(Theme.accent)
                .task { await scorebook.load() }
        }
    }
}
