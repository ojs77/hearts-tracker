import SwiftUI

@main
struct HeartsTrackerApp: App {
    var body: some Scene {
        WindowGroup {
            GamesView()
                .tint(Theme.deepRed)
        }
    }
}
