/// `from` counts as `into`. Games and player records do not change.
public struct PlayerMerge: Equatable, Sendable, Codable, Identifiable {
    public let id: String
    public let from: PlayerID
    public let into: PlayerID

    public init(id: String, from: PlayerID, into: PlayerID) {
        self.id = id
        self.from = from
        self.into = into
    }
}

/// Who each merged player counts as. A chain of merges ends at a player that is not merged.
struct MergeMap {
    private let next: [PlayerID: PlayerID]

    init(_ merges: [PlayerMerge]) {
        next = Dictionary(merges.map { ($0.from, $0.into) }, uniquingKeysWith: { first, _ in first })
    }

    func survivor(of player: PlayerID) -> PlayerID {
        var current = player
        var seen: Set<PlayerID> = [current]
        while let following = next[current], seen.insert(following).inserted {
            current = following
        }
        return current
    }

    /// Who each player of a game counts as. Those who would count as one player stay apart,
    /// because one person cannot sit twice in a game.
    func seats(_ players: [PlayerID]) -> [PlayerID: PlayerID] {
        let seated = players.map { (player: $0, survivor: survivor(of: $0)) }
        let count = Dictionary(seated.map { ($0.survivor, 1) }, uniquingKeysWith: +)
        return Dictionary(
            seated.map { ($0.player, count[$0.survivor] == 1 ? $0.survivor : $0.player) },
            uniquingKeysWith: { first, _ in first })
    }
}
