/// The result of a game in words, for the screens and for "Share result".
public struct GameSummary {
    private let game: Game
    private let name: (PlayerID) -> String

    public init(game: Game, name: @escaping (PlayerID) -> String) {
        self.game = game
        self.name = name
    }

    /// Nil for a game without a result.
    public var headline: String? {
        guard let best = bestTotal else { return nil }
        let verb = game.winners.count > 1 ? "share the win" : "wins"
        return "\(winnerNames) \(verb) with \(best)"
    }

    /// The headline for a list of earlier games.
    public var pastHeadline: String? {
        guard let best = bestTotal else { return nil }
        guard game.winners.count > 1 else { return "\(winnerNames) won with \(best)" }
        return "\(winnerNames) shared the win"
    }

    public var shareText: String {
        let totals = game.totals
        // The sort is stable, so equal totals stay in seat order.
        let standings = game.players.sorted { totals[$0, default: 0] < totals[$1, default: 0] }
        let lines = standings.map { player in
            let place = 1 + standings.filter { totals[$0, default: 0] < totals[player, default: 0] }.count
            return "\(place). \(name(player)) \(totals[player, default: 0])"
        }
        let rounds = game.rounds.count == 1 ? "1 round" : "\(game.rounds.count) rounds"
        return (["Hearts: \(headline ?? "no result")"] + lines + ["\(rounds), played to \(game.rules.target)"])
            .joined(separator: "\n")
    }

    private var bestTotal: Int? {
        game.winners.first.flatMap { game.totals[$0] }
    }

    private var winnerNames: String {
        let names = game.winners.map(name)
        guard names.count > 1 else { return names.first ?? "" }
        return names.dropLast().joined(separator: ", ") + " and " + names[names.count - 1]
    }
}
