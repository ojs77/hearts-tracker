import Foundation

/// The facts of one round. Points and moons are calculated from them.
public struct Round: Equatable, Sendable, Codable, Identifiable {
    public static let heartsInDeck = 13
    public static let queenPoints = 13
    public static let moonPoints = heartsInDeck + queenPoints

    public let id: UUID
    /// Hearts taken by each player. A player who is not listed took none.
    public let hearts: [PlayerID: Int]
    /// The player who took the Queen of Spades.
    public let queenHolder: PlayerID

    public init(id: UUID = UUID(), hearts: [PlayerID: Int], queenHolder: PlayerID) {
        self.id = id
        self.hearts = hearts
        self.queenHolder = queenHolder
    }

    /// The player who took all the hearts and the Queen.
    public var moonShooter: PlayerID? {
        hearts[queenHolder] == Self.heartsInDeck ? queenHolder : nil
    }

    public func points(for player: PlayerID) -> Int {
        if let moonShooter {
            return player == moonShooter ? 0 : Self.moonPoints
        }
        return hearts[player, default: 0] + (player == queenHolder ? Self.queenPoints : 0)
    }

    func isPossible(with players: [PlayerID]) -> Bool {
        players.contains(queenHolder)
            && hearts.keys.allSatisfy(players.contains)
            && hearts.values.allSatisfy { (0...Self.heartsInDeck).contains($0) }
            && hearts.values.reduce(0, +) == Self.heartsInDeck
    }
}
