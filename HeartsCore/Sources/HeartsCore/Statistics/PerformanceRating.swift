/// How well each player did in one round, against the average of the table.
/// The scores of a round sum to zero.
struct RoundPerformance {
    /// The swing of random points is `swing * sqrt(n - 1) / n` for n players.
    private static let swing = 13.49
    /// Simulated card play swings this much more than random points.
    private static let cardPlayFactor = 1.25
    private static let limit = 2.0

    /// Higher is better.
    let scores: [PlayerID: Double]

    init(round: Round, players: [PlayerID]) {
        let count = Double(players.count)
        let points = players.map { Double(round.points(for: $0)) }
        let average = points.reduce(0, +) / count
        let unit = Self.cardPlayFactor * Self.swing * (count - 1).squareRoot() / count
        var values = points.map { (average - $0) / unit }
        let largest = values.map(abs).max() ?? 0
        // The whole round is scaled, so the sum stays at zero.
        if largest > Self.limit {
            values = values.map { $0 * Self.limit / largest }
        }
        scores = Dictionary(uniqueKeysWithValues: zip(players, values))
    }
}

/// The rating of a set of rounds. 100 is average and higher is better.
struct PerformanceRating {
    private static let average = 100.0
    /// Rounds of average play that are added, so a few rounds move the rating only a little.
    private static let smoothingRounds = 50.0
    static let gamesForFullRating = 5

    /// The smoothed rating, which ranks the players.
    static func smoothed(total: Double, rounds: Int) -> Double {
        average + average * total / (Double(rounds) + smoothingRounds)
    }

    /// The rating of one game, not smoothed. The form chart uses it.
    static func ofGame(total: Double, rounds: Int) -> Double {
        average + average * total / Double(rounds)
    }
}
