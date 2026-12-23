/// Everything that the leaderboard and the player pages show, calculated once,
/// so that a page opens with no more work.
public struct StatisticsReport: Equatable, Sendable {
    public let leaderboard: [LeaderboardEntry]
    private let players: [PlayerID: PlayerStatistics]

    public init(
        games: [Game], filter: StatisticsFilter = StatisticsFilter(), merges: [PlayerMerge] = []
    ) {
        let statistics = Statistics(games: games, filter: filter, merges: merges)
        leaderboard = statistics.leaderboard
        players = Dictionary(
            uniqueKeysWithValues: leaderboard.compactMap { entry in
                statistics.player(entry.record.player).map { (entry.record.player, $0) }
            })
    }

    /// Nil for a player without a counted game.
    public func player(_ player: PlayerID) -> PlayerStatistics? {
        players[player]
    }
}

/// Calculates reports away from the main actor, so the screens do not wait.
public actor StatisticsCalculator {
    public init() {}

    public func report(
        games: [Game], filter: StatisticsFilter, merges: [PlayerMerge] = []
    ) -> StatisticsReport {
        StatisticsReport(games: games, filter: filter, merges: merges)
    }
}
