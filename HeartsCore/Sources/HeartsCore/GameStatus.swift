public enum GameStatus: String, Equatable, Sendable, Codable {
    case active
    case paused
    case finished
    case endedCounted
    case endedNoResult

    /// A game in play can still reach the target or be ended early.
    var isInPlay: Bool { self == .active || self == .paused }

    var isOver: Bool { !isInPlay }
}
