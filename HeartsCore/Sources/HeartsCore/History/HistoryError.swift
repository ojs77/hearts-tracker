import Foundation

/// Why a change to shared history was not made.
public enum HistoryError: Error, Equatable, LocalizedError {
    case signedOut
    case unreachable
    case blocked
    case limited
    /// The phone still has edits of this game that the server does not have.
    case notUploaded
    /// Another change came first. The phone now has the current game.
    case changed
    /// The game is in play, and another phone scores it.
    case notController
    case deleted
    case notFinished
    case notAdmin
    case playerTaken
    case playerMerged
    case bothLinked
    case laterMerge
    case unknownPlayer
    case notFound
    case newerVersion
    case refused(reason: String)
    case server

    public var errorDescription: String? {
        switch self {
        case .signedOut: "Sign in on the Account screen first."
        case .unreachable: "This needs a connection. Check it and try again."
        case .blocked: "This account is blocked."
        case .limited: "The server limit is reached. Try again later."
        case .notUploaded: "This game has edits that are not uploaded. Upload them first."
        case .changed: "The game changed. This is the new version. Make your change again."
        case .notController: "Another phone scores this game. Take over scoring first."
        case .deleted: "This game is deleted."
        case .notFinished: "This game is still in play."
        case .notAdmin: "Only the owner can restore games."
        case .playerTaken: "Another account has this player."
        case .playerMerged: "One of these players is merged already."
        case .bothLinked: "Both players have an account. One account must remove its link first."
        case .laterMerge: "Undo the later merge first."
        case .unknownPlayer: "The server does not know this player. Upload a game with the player first."
        case .notFound: "The server does not have this."
        case .newerVersion: "A newer version of the app wrote this game."
        case .refused(let reason): "The server refused the change (\(reason))."
        case .server: "The server has a fault. Try again later."
        }
    }
}
