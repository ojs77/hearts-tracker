/// The counted games of one player, oldest first, and the figures made from them.
struct PlayerHistory {
    private static let formGames = 10

    let player: PlayerID
    private let games: [(game: CountedGame, facts: PlayerGameFacts)]

    /// `games` must be oldest first.
    init(player: PlayerID, games: [CountedGame]) {
        self.player = player
        self.games = games.compactMap { game in game.facts[player].map { (game, $0) } }
    }

    var record: PlayerRecord {
        PlayerRecord(
            player: player,
            rating: PerformanceRating.smoothed(
                total: games.reduce(0) { $0 + $1.facts.performance }, rounds: rounds),
            games: games.count,
            wins: games.count { $0.facts.won },
            averagePlace: Double(sum(\.place)) / Double(games.count))
    }

    /// Nil for a player without a counted game.
    var statistics: PlayerStatistics? {
        guard !games.isEmpty else { return nil }
        return PlayerStatistics(
            record: record,
            queenRate: Double(sum(\.queens)) / Double(rounds),
            moons: sum(\.moons),
            cleanRoundRate: Double(sum(\.cleanRounds)) / Double(rounds),
            results: results.reversed(),
            form: form,
            headToHead: opponents)
    }

    func headToHead(against opponent: PlayerID) -> HeadToHead {
        let totals = games.compactMap { entry in
            entry.game.facts[opponent].map { (own: entry.facts.total, other: $0.total) }
        }
        return HeadToHead(
            opponent: opponent,
            games: totals.count,
            ahead: totals.count { $0.own < $0.other },
            behind: totals.count { $0.own > $0.other })
    }

    private var rounds: Int { sum(\.rounds) }

    private func sum(_ value: KeyPath<PlayerGameFacts, Int>) -> Int {
        games.reduce(0) { $0 + $1.facts[keyPath: value] }
    }

    private var results: [PlayerGameResult] {
        games.map { game, facts in
            PlayerGameResult(
                gameID: game.id, date: game.date, playerCount: game.players.count,
                total: facts.total, place: facts.place, won: facts.won, score: facts.score)
        }
    }

    private var form: [FormPoint] {
        games.indices.map { index in
            let recent = games[max(0, index - Self.formGames + 1)...index]
            let value = recent.reduce(0) { $0 + $1.facts.score } / Double(recent.count)
            return FormPoint(date: games[index].game.date, value: value)
        }
    }

    private var opponents: [HeadToHead] {
        Set(games.flatMap(\.game.players))
            .subtracting([player])
            .map { headToHead(against: $0) }
            .sorted { ($1.games, $0.opponent.rawValue) < ($0.games, $1.opponent.rawValue) }
    }
}
