import Foundation

public enum AccountError: Error, Equatable, LocalizedError {
    case refused
    case sessionEnded
    /// The owner blocked the account.
    case blocked
    /// Too many requests or writes. Waiting cures it.
    case limited
    case unreachable
    case server(status: Int)
    case unexpectedReply
    case playerTaken
    case unknownPlayer

    public var errorDescription: String? {
        switch self {
        case .refused: "The server refused the Google sign-in."
        case .sessionEnded: "Your session ended. Sign in again."
        case .blocked: "This account is blocked. Scoring still works on this phone."
        case .limited: "The server limit is reached. Try again later."
        case .unreachable: "The server cannot be reached. Check the connection and try again."
        case .server(let status): "The server has a fault (status \(status)). Try again later."
        case .unexpectedReply: "The server sent a reply that the app cannot read."
        case .playerTaken: "Another account has this player."
        case .unknownPlayer: "The server does not know this player. Upload a game with the player first."
        }
    }
}
