import GoogleSignIn
import HeartsCore
import SwiftUI

@main
struct HeartsTrackerApp: App {
    @State private var scorebook = Scorebook(
        folder: AppServices.folder, gameStore: AppServices.gameStore, playerStore: AppServices.playerStore)
    @State private var navigator = Navigator()

    var body: some Scene {
        WindowGroup {
            GamesView()
                .modifier(ScreenStaysOnWhileScoring())
                .environment(scorebook)
                .environment(navigator)
                .tint(Theme.accent)
                .onOpenURL { GIDSignIn.sharedInstance.handle($0) }
                .task { await scorebook.load() }
                .task {
                    let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString")
                    try? await AppServices.log.record(
                        .appStarted(version: (version as? String).flatMap(AppVersion.init)))
                }
        }
    }
}
