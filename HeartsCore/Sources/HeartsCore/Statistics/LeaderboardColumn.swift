import Foundation

/// A heading of the leaderboard. A tap on it sorts by that column.
public enum LeaderboardColumn: CaseIterable, Sendable {
    case player, rating, wins, finish, games

    /// The best value first, and names from A. Provisional players stay last.
    /// Equal values keep the order by rating.
    public func sorted(_ entries: [LeaderboardEntry], name: (PlayerID) -> String) -> [LeaderboardEntry] {
        entries.sorted { first, second in
            if first.record.isProvisional != second.record.isProvisional {
                return second.record.isProvisional
            }
            return precedes(first.record, second.record, name: name)
        }
    }

    private func precedes(
        _ first: PlayerRecord, _ second: PlayerRecord, name: (PlayerID) -> String
    ) -> Bool {
        switch self {
        case .player:
            name(first.player).localizedCaseInsensitiveCompare(name(second.player)) == .orderedAscending
        case .rating: first.rating > second.rating
        case .wins: first.winRate > second.winRate
        case .finish: first.averagePlace < second.averagePlace
        case .games: first.games > second.games
        }
    }
}
