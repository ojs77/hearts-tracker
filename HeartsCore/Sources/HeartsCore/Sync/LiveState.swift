import Foundation

/// What the open game is for this phone.
public enum LiveState: Equatable, Sendable {
    case scoring
    /// The other phone asked, and the server has not confirmed the handover yet.
    case handingOver
    /// This phone scores on, but the server's game is scored by another phone.
    case keptApart
    /// - isLive: `false` when the last check got no answer.
    case watching(isLive: Bool, scorer: PlayerID?)
    /// This phone asked to take over and waits for the scorer's phone.
    case asking(scorer: PlayerID?, isTakingLong: Bool)

    /// The line above the score controls. Empty while this phone scores.
    public func notice(_ name: (PlayerID) -> String) -> String {
        switch self {
        case .scoring: ""
        case .handingOver: "Handing over"
        case .keptApart: "Another phone scores this game. Rounds that you add here are kept apart."
        case .watching(_, let scorer):
            scorer.map { "\(name($0)) is scoring" } ?? "Another phone scores this game."
        case .asking(let scorer, false): "Waiting for \(scorer.map { "\(name($0))'s" } ?? "the scorer's") phone"
        case .asking(let scorer, true): "Ask \(scorer.map(name) ?? "the scorer") to unlock their phone"
        }
    }
}

/// Why a request to take over did not go through.
public enum LiveProblem: Equatable, Sendable {
    case signedOut
    case blocked
    case limited
    case noConnection
    case serverFault
    case anotherPhoneAsked
    /// This phone has rounds that the server does not have. They go up first.
    case roundsToUpload
    /// The server does not have the game, so only this phone knows it.
    case notOnServer
    case gameOver

    public var message: String {
        switch self {
        case .signedOut: "Sign in to take over scoring."
        case .blocked: "This account is blocked."
        case .limited: "The server limit is reached. Try again later."
        case .noConnection: "No connection."
        case .serverFault: "The server has a fault. Try again."
        case .anotherPhoneAsked: "Another phone asked first."
        case .roundsToUpload: "Rounds on this phone are not uploaded yet."
        case .notOnServer: "The server does not have this game."
        case .gameOver: "This game is over."
        }
    }
}

/// The answer to one check.
public struct LiveReport: Equatable, Sendable {
    public let state: LiveState
    public var problem: LiveProblem?
    public var changes = SyncChanges()
}
