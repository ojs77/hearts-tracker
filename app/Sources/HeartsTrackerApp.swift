import GoogleSignIn
import HeartsCore
import SwiftUI

@main
struct HeartsTrackerApp: App {
    @Environment(\.scenePhase) private var scenePhase
    @State private var scorebook: Scorebook
    @State private var sync: SyncModel
    @State private var live: LiveModel
    @State private var navigator = Navigator()
    @State private var statistics = StatisticsModel()

    init() {
        let scorebook = Scorebook(
            folder: AppServices.folder, gameStore: AppServices.gameStore, playerStore: AppServices.playerStore)
        _scorebook = State(initialValue: scorebook)
        _sync = State(initialValue: SyncModel(scorebook: scorebook))
        _live = State(initialValue: LiveModel(scorebook: scorebook))
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .modifier(ScreenStaysOnWhileScoring())
                .modifier(FollowsLiveGame())
                .environment(live)
                .environment(scorebook)
                .environment(sync)
                .environment(navigator)
                .environment(statistics)
                .tint(Theme.accent)
                .onOpenURL { GIDSignIn.sharedInstance.handle($0) }
                .task {
                    await scorebook.load()
                    await sync.run(.appOpened)
                }
                .task { await sync.watchNetwork() }
                .onChange(of: scenePhase) { before, _ in
                    if before == .background { Task { await sync.run(.appOpened) } }
                }
                .task {
                    let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString")
                    try? await AppServices.log.record(
                        .appStarted(version: (version as? String).flatMap(AppVersion.init)))
                }
        }
    }
}
