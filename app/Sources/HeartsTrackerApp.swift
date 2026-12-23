import GoogleSignIn
import HeartsCore
import SwiftUI

@main
struct HeartsTrackerApp: App {
    @State private var scorebook = Scorebook(
        folder: AppServices.folder, gameStore: AppServices.gameStore, playerStore: AppServices.playerStore)
    @State private var navigator = Navigator()
    @State private var statistics = StatisticsModel()

    var body: some Scene {
        WindowGroup {
            RootView()
                .modifier(ScreenStaysOnWhileScoring())
                .environment(scorebook)
                .environment(navigator)
                .environment(statistics)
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
