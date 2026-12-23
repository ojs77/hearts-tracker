import Foundation

/// Why the app asks the server now.
public enum SyncTrigger: Sendable {
    /// After a save, which includes a pause and the end of a game.
    case saved
    case appOpened
    case networkReturned
    case signedIn
    /// The user pulled the list of games down.
    case refresh
    /// The wait that the server asked for is over.
    case retry

    /// The list of all games is large, so a save does not fetch it.
    var downloads: Bool { self != .saved && self != .retry }
}

/// What keeps the waiting games on the phone.
public enum SyncHold: Equatable, Sendable {
    case signedOut
    case blocked
    case limited(until: Date)
    case unreachable
    case serverFault
}

/// What the Games screen says about uploads.
public struct SyncStatus: Equatable, Sendable {
    /// Games with edits that the server does not have.
    public let waiting: Int
    /// Waiting games that the server refused. They are not sent again until they change.
    public let refused: Int
    public let hold: SyncHold?

    public init(waiting: Int, refused: Int = 0, hold: SyncHold? = nil) {
        self.waiting = waiting
        self.refused = refused
        self.hold = hold
    }

    /// Nil when every game is on the server.
    public var line: String? {
        guard waiting > 0 else { return nil }
        var parts = ["\(waiting == 1 ? "1 game" : "\(waiting) games") waiting to upload"]
        switch hold {
        case .signedOut: parts.append("Sign in to upload")
        case .blocked: parts.append("This account is blocked")
        case .limited: parts.append("Upload limit reached, the app tries again later")
        case .unreachable: parts.append("No connection")
        case .serverFault: parts.append("The server has a fault")
        case nil: break
        }
        if refused > 0 { parts.append("The server refused \(refused)") }
        return parts.count == 1 ? parts[0] : parts.joined(separator: ". ") + "."
    }
}

/// What a sync brought to the phone. It is in the files already.
public struct SyncChanges: Equatable, Sendable {
    public var games: [Game] = []
    /// Games that are deleted on the server.
    public var removed: [UUID] = []
    public var players: [Player] = []
    /// The complete list of the server, or `nil` when the players were not downloaded.
    public var merges: [PlayerMerge]?
    /// Games whose edits the server took during this pass.
    public var confirmed: [UUID] = []
}

public struct SyncReport: Equatable, Sendable {
    public let status: SyncStatus
    public let changes: SyncChanges
    /// When the app must try again, if the server asked it to wait.
    public let retryAt: Date?
}
