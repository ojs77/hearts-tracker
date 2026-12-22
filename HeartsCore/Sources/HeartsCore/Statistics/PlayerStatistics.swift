import Foundation

/// The figures of one player that the leaderboard and the player page show.
public struct PlayerRecord: Equatable, Sendable {
    public let player: PlayerID
    /// Not rounded.
    public let rating: Double
    public let games: Int
    /// A shared win counts as a win.
    public let wins: Int
    public let averagePlace: Double

    public var winRate: Double { Double(wins) / Double(games) }
    public var isProvisional: Bool { games < PerformanceRating.gamesForFullRating }
}

public struct LeaderboardEntry: Equatable, Sendable {
    /// Nil for a provisional player.
    public let rank: Int?
    public let record: PlayerRecord
}

/// One game in the history of a player.
public struct PlayerGameResult: Equatable, Sendable {
    public let gameID: UUID
    public let date: Date
    public let playerCount: Int
    public let total: Int
    public let place: Int
    public let won: Bool
    /// The rating of this game alone. It compares games with different table sizes.
    public let score: Double
}

/// One point of the form chart.
public struct FormPoint: Equatable, Sendable {
    public let date: Date
    /// The average score of this game and up to nine games before it.
    public let value: Double
}

/// A player compared with one opponent, in the games that both played.
public struct HeadToHead: Equatable, Sendable {
    public let opponent: PlayerID
    public let games: Int
    /// Games with a lower total than the opponent.
    public let ahead: Int
    public let behind: Int

    public var level: Int { games - ahead - behind }

    public init(opponent: PlayerID, games: Int, ahead: Int, behind: Int) {
        self.opponent = opponent
        self.games = games
        self.ahead = ahead
        self.behind = behind
    }
}

/// Everything that the player page shows.
public struct PlayerStatistics: Equatable, Sendable {
    public let record: PlayerRecord
    /// The part of all rounds in which the player took the Queen of Spades, 0 to 1.
    public let queenRate: Double
    public let moons: Int
    /// The part of all rounds that added no points, 0 to 1.
    public let cleanRoundRate: Double
    /// Newest first.
    public let results: [PlayerGameResult]
    /// Oldest first.
    public let form: [FormPoint]
    /// Most shared games first.
    public let headToHead: [HeadToHead]

    public var bestGame: PlayerGameResult? { results.max { $0.score < $1.score } }
    public var worstGame: PlayerGameResult? { results.min { $0.score < $1.score } }
}
