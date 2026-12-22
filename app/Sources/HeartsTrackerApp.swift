import HeartsCore
import SwiftUI

@main
struct HeartsTrackerApp: App {
    var body: some Scene {
        WindowGroup {
            GamesView()
                .tint(Theme.deepRed)
                .task {
                    let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString")
                    try? await AppServices.log.record(
                        .appStarted(version: (version as? String).flatMap(AppVersion.init)))
                }
        }
    }
}
