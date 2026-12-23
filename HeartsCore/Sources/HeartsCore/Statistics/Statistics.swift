/// The statistics of a set of games, for the leaderboard, player and head to head screens.
/// Only games with a result count.
public struct Statistics: Sendable {
    /// Oldest first.
    private let games: [CountedGame]

    public init(
        games: [Game], filter: StatisticsFilter = StatisticsFilter(), merges: [PlayerMerge] = []
    ) {
        let map = MergeMap(merges)
        self.games = games.filter(filter.includes)
            .compactMap { CountedGame($0, merges: map) }
            .sorted { ($0.date, $0.id.uuidString) < ($1.date, $1.id.uuidString) }
    }

    /// Best rating first. Provisional players come after all the others.
    public var leaderboard: [LeaderboardEntry] {
        let records = Set(games.flatMap(\.players))
            .map { history(of: $0).record }
            .sorted { first, second in
                if first.isProvisional != second.isProvisional { return second.isProvisional }
                if first.rating != second.rating { return first.rating > second.rating }
                return first.player.rawValue < second.player.rawValue
            }
        return records.map { record in
            let rank = 1 + records.count { !$0.isProvisional && $0.rating > record.rating }
            return LeaderboardEntry(rank: record.isProvisional ? nil : rank, record: record)
        }
    }

    /// Nil for a player without a counted game.
    public func player(_ player: PlayerID) -> PlayerStatistics? {
        history(of: player).statistics
    }

    public func headToHead(_ player: PlayerID, against opponent: PlayerID) -> HeadToHead {
        history(of: player).headToHead(against: opponent)
    }

    private func history(of player: PlayerID) -> PlayerHistory {
        PlayerHistory(player: player, games: games)
    }
}
