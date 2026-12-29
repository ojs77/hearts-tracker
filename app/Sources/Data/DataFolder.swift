import Foundation

/// Where the app keeps its files.
struct DataFolder: Sendable {
    let url: URL

    var games: URL { url.appendingPathComponent("Games", isDirectory: true) }
    var players: URL { url.appendingPathComponent("players.json") }
    var deviceID: URL { url.appendingPathComponent("device-id") }

    /// A UI test gives each test its own folder, so that no test touches other data.
    static func forThisLaunch() -> DataFolder {
        let support = URL.applicationSupportDirectory
        #if DEBUG
            if let name = UserDefaults.standard.string(forKey: "uiTestFolder") {
                return DataFolder(url: support.appendingPathComponent("UITests/\(name)"))
            }
        #endif
        return DataFolder(url: support)
    }
}
