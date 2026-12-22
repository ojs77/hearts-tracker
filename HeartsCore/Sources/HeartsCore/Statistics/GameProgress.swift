/// The totals after one round of a game.
public struct RoundStanding: Equatable, Sendable {
    /// 1 for the first round.
    public let number: Int
    public let totals: [PlayerID: Int]
    /// The players with the lowest total, in seat order.
    public let leaders: [PlayerID]
}

/// A round after which no earlier leader is still in the lead.
public struct LeadChange: Equatable, Sendable {
    public let round: Int
    public let from: [PlayerID]
    public let to: [PlayerID]

    public init(round: Int, from: [PlayerID], to: [PlayerID]) {
        self.round = round
        self.from = from
        self.to = to
    }
}

/// How a game went, for the game page. This works for a game in every status.
public struct GameProgress: Equatable, Sendable {
    public let rounds: [RoundStanding]

    public init(game: Game) {
        var totals = Dictionary(uniqueKeysWithValues: game.players.map { ($0, 0) })
        rounds = game.rounds.enumerated().map { index, round in
            for player in game.players {
                totals[player, default: 0] += round.points(for: player)
            }
            let lowest = totals.values.min()
            return RoundStanding(
                number: index + 1, totals: totals,
                leaders: game.players.filter { totals[$0] == lowest })
        }
    }

    public var leadChanges: [LeadChange] {
        zip(rounds, rounds.dropFirst()).compactMap { before, after in
            guard Set(before.leaders).isDisjoint(with: after.leaders) else { return nil }
            return LeadChange(round: after.number, from: before.leaders, to: after.leaders)
        }
    }
}
