import Foundation
import HeartsCore

/// The one game store and the one log of the app. Every screen uses these.
enum AppServices {
    static let folder = DataFolder.forThisLaunch()
    /// A game directory has one store, so that there is one writer of game files.
    static let gameStore = GameStore(directory: folder.games)
    static let playerStore = PlayerStore(url: folder.players)
    static let deviceID = DeviceIDStore(url: folder.deviceID)
    static let log = AppLog(file: folder.url.appending(path: "app-log.txt"))
    /// `nil` when the build has no sign-in settings.
    static let signIn = SignInConfiguration(info: Bundle.main.infoDictionary ?? [:])
    /// One engine, so that the app knows which games it asked for.
    static let live = signIn.map {
        LiveEngine(
            baseURL: $0.apiBaseURL, transport: URLSessionTransport(), tokens: KeychainSessionTokenStore(),
            games: gameStore, players: playerStore, device: deviceID)
    }
}
