import Foundation

/// A round while the scorer enters it: one tap for each player, in seat order.
public struct RoundDraft: Equatable, Sendable {
    public let players: [PlayerID]
    /// The player whose hearts the next number sets.
    public private(set) var selected: PlayerID?
    public private(set) var queenHolder: PlayerID?
    private var hearts: [PlayerID: Int]
    /// The player whose number the draft filled in, not the scorer.
    private var filledPlayer: PlayerID?
    private var queenWasFilled = false
    private let roundID: UUID

    public init(players: [PlayerID]) {
        self.players = players
        selected = players.first
        hearts = [:]
        roundID = UUID()
    }

    public init(players: [PlayerID], editing round: Round) {
        self.players = players
        selected = nil
        queenHolder = round.queenHolder
        hearts = Dictionary(
            uniqueKeysWithValues: players.map { ($0, round.hearts[$0, default: 0]) })
        roundID = round.id
    }

    // MARK: State

    public func hearts(of player: PlayerID) -> Int? {
        hearts[player]
    }

    /// Nil until the hearts of the player are known.
    public func points(of player: PlayerID) -> Int? {
        guard hearts[player] != nil else { return nil }
        let nobody = PlayerID("")
        return Round(hearts: hearts, queenHolder: queenHolder ?? nobody).points(for: player)
    }

    /// The largest number that the selected player can have.
    public var heartsAvailable: Int {
        guard let selected else { return 0 }
        let others = hearts.filter { $0.key != selected && $0.key != filledPlayer }
        return Round.heartsInDeck - others.values.reduce(0, +)
    }

    public var heartsMissing: Int {
        Round.heartsInDeck - hearts.values.reduce(0, +)
    }

    /// Nil until the round is complete.
    public var round: Round? {
        guard let queenHolder, hearts.count == players.count, heartsMissing == 0 else { return nil }
        return Round(id: roundID, hearts: hearts, queenHolder: queenHolder)
    }

    // MARK: Entry

    public mutating func select(_ player: PlayerID) {
        guard players.contains(player) else { return }
        selected = player
    }

    public mutating func takeHearts(_ count: Int) {
        guard let player = selected, (0...heartsAvailable).contains(count) else { return }
        if let filledPlayer, filledPlayer != player { hearts[filledPlayer] = nil }
        filledPlayer = nil
        hearts[player] = count

        let open = players.filter { hearts[$0] == nil }
        if open.count == 1, let last = open.first {
            hearts[last] = heartsMissing
            filledPlayer = last
            if queenHolder == nil || queenWasFilled {
                queenHolder = last
                queenWasFilled = true
            }
            selected = nil
        } else {
            if queenWasFilled {
                queenHolder = nil
                queenWasFilled = false
            }
            let seat = players.firstIndex(of: player) ?? 0
            selected = open.first { players.firstIndex(of: $0)! > seat } ?? open.first
        }
    }

    public mutating func toggleQueen() {
        guard let selected else { return }
        queenHolder = queenHolder == selected ? nil : selected
        queenWasFilled = false
    }

    public mutating func shootMoon() {
        guard let shooter = selected else { return }
        hearts = Dictionary(
            uniqueKeysWithValues: players.map { ($0, $0 == shooter ? Round.heartsInDeck : 0) })
        queenHolder = shooter
        queenWasFilled = false
        filledPlayer = nil
        selected = nil
    }
}
