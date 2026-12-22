import Foundation

public enum AccountError: Error, Equatable, LocalizedError {
    case refused
    case sessionEnded
    case unreachable
    case server(status: Int)
    case unexpectedReply

    public var errorDescription: String? {
        switch self {
        case .refused: "The server refused the Google sign-in."
        case .sessionEnded: "Your session ended. Sign in again."
        case .unreachable: "The server cannot be reached. Check the connection and try again."
        case .server(let status): "The server has a fault (status \(status)). Try again later."
        case .unexpectedReply: "The server sent a reply that the app cannot read."
        }
    }
}
