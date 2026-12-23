import Foundation

/// What one player did in one game.
struct PlayerGameFacts {
    let total: Int
    /// 1 is best. Equal totals share a place.
    let place: Int
    let won: Bool
    let rounds: Int
    /// The sum of the round performance scores.
    let performance: Double
    let queens: Int
    let moons: Int
    /// Rounds that added no points.
    let cleanRounds: Int

    var score: Double { PerformanceRating.ofGame(total: performance, rounds: rounds) }
}

/// A game that has a result, with the facts of each player calculated once.
struct CountedGame {
    let id: UUID
    let date: Date
    let players: [PlayerID]
    let facts: [PlayerID: PlayerGameFacts]

    /// Nil for a game without a result.
    /// - Parameter merges: A merged player counts as the player that it was merged into.
    init?(_ game: Game, merges: MergeMap = MergeMap([])) {
        let winners = Set(game.winners)
        guard !winners.isEmpty else { return nil }
        id = game.id
        date = game.startedAt
        let seats = merges.seats(game.players)
        players = game.players.map { seats[$0, default: $0] }
        let totals = game.totals
        let performances = game.rounds.map { RoundPerformance(round: $0, players: game.players) }
        facts = Dictionary(
            uniqueKeysWithValues: game.players.map { player in
                let total = totals[player, default: 0]
                let facts = PlayerGameFacts(
                    total: total,
                    place: 1 + totals.values.count { $0 < total },
                    won: winners.contains(player),
                    rounds: game.rounds.count,
                    performance: performances.reduce(0) { $0 + $1.scores[player, default: 0] },
                    queens: game.rounds.count { $0.queenHolder == player },
                    moons: game.rounds.count { $0.moonShooter == player },
                    cleanRounds: game.rounds.count { $0.points(for: player) == 0 })
                return (seats[player, default: player], facts)
            })
    }
}
