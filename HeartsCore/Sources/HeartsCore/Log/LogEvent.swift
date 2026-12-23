import Foundation

/// What the app log can say. No case takes free text, so the log cannot hold a name,
/// an email address or a token. Keep it so when you add a case.
public enum LogEvent: Equatable, Sendable {
    case appStarted(version: AppVersion?)
    case exportPrepared(games: Int, unreadable: Int)
    case unreadableGameFile(GameFileProblem)
    case failed(LogAction, ErrorCode)
    case gamesHeld(SyncStatus)

    var message: String {
        switch self {
        case .appStarted(let version):
            "app started, version \(version?.text ?? "unknown")"
        case .exportPrepared(let games, let unreadable):
            "export prepared: \(games) games, \(unreadable) unreadable files"
        case .unreadableGameFile(.damaged):
            "unreadable game file: damaged"
        case .unreadableGameFile(.newerSchema(let version)):
            "unreadable game file: newer schema \(version)"
        case .failed(let action, let error):
            "\(action.rawValue) failed: \(error.domain) \(error.code)"
        case .gamesHeld(let status):
            // The line holds only counts and fixed words.
            "sync: \(status.line ?? "nothing waiting")"
        }
    }
}

public enum LogAction: String, Sendable {
    case export
    case signIn = "sign-in"
}

/// The domain and number of an error. Its description can hold paths or personal data.
public struct ErrorCode: Equatable, Sendable {
    let domain: String
    let code: Int

    public init(_ error: any Error) {
        let error = error as NSError
        domain = error.domain
        code = error.code
    }
}

/// A version number such as 0.1.0.
public struct AppVersion: Equatable, Sendable {
    let text: String

    public init?(_ text: String) {
        guard !text.isEmpty, text.allSatisfy({ "0123456789.".contains($0) }) else { return nil }
        self.text = text
    }
}
