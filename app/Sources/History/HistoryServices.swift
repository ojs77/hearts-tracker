import Foundation
import HeartsCore

extension AppServices {
    /// Changes to shared history. `nil` when the build has no sign-in settings.
    static let history: GameHistory? = {
        #if DEBUG
            if DemoServer.isRequested { return makeHistory(at: DemoServer.url, DemoServer(), DemoServer.Tokens()) }
        #endif
        return signIn.map { makeHistory(at: $0.apiBaseURL, URLSessionTransport(), KeychainSessionTokenStore()) }
    }()

    private static func makeHistory(
        at url: URL, _ transport: any APITransport, _ tokens: any SessionTokenStore
    ) -> GameHistory {
        GameHistory(baseURL: url, transport: transport, tokens: tokens, games: gameStore, device: deviceID)
    }
}
