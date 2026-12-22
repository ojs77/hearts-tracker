import Foundation

/// Which games the statistics use. A nil value does not limit.
public struct StatisticsFilter: Equatable, Sendable {
    /// The first and last start time that count. Both are included.
    public var from: Date?
    public var through: Date?
    public var playerCount: Int?

    public init(from: Date? = nil, through: Date? = nil, playerCount: Int? = nil) {
        self.from = from
        self.through = through
        self.playerCount = playerCount
    }

    func includes(_ game: Game) -> Bool {
        if let from, game.startedAt < from { return false }
        if let through, game.startedAt > through { return false }
        if let playerCount, game.players.count != playerCount { return false }
        return true
    }
}
