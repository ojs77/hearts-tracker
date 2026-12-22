import Foundation

/// One game (also called a session). Every change keeps the game within the rules.
public struct Game: Equatable, Sendable, Identifiable {
    public let id: UUID
    public let rules: GameRules
    /// In seat order.
    public private(set) var players: [PlayerID]
    public private(set) var rounds: [Round]
    public private(set) var status: GameStatus
    public let startedAt: Date
    public private(set) var updatedAt: Date
    public private(set) var endedAt: Date?

    public init(
        id: UUID = UUID(), players: [PlayerID], rules: GameRules = GameRules(), at time: Date = Date()
    ) throws {
        self.id = id
        self.rules = rules
        self.players = players
        rounds = []
        status = .active
        startedAt = time.wholeSeconds
        updatedAt = startedAt
        try validate()
    }

    // MARK: Results

    public var totals: [PlayerID: Int] {
        Dictionary(
            players.map { player in (player, rounds.reduce(0) { $0 + $1.points(for: player) }) },
            uniquingKeysWith: { first, _ in first })
    }

    /// The players with the lowest total. Empty before the first round.
    public var leaders: [PlayerID] {
        guard !rounds.isEmpty, let lowest = totals.values.min() else { return [] }
        return players.filter { totals[$0] == lowest }
    }

    /// Empty until the game has a result. Equal lowest totals share the win.
    public var winners: [PlayerID] {
        let hasResult = status == .endedCounted || (status == .finished && isTargetReached)
        guard hasResult, let lowest = totals.values.min() else { return [] }
        return players.filter { totals[$0] == lowest }
    }

    /// An edit left a finished game with no player at the target.
    /// The scorer must reopen the game or end it.
    public var needsEndDecision: Bool {
        status == .finished && !isTargetReached
    }

    private var isTargetReached: Bool {
        totals.values.contains { $0 >= rules.target }
    }

    // MARK: Changes

    public mutating func add(_ round: Round, at time: Date = Date()) throws {
        guard status == .active else { throw GameError.notAllowedNow }
        guard rounds.count < GameRules.maximumRounds else { throw GameError.tooManyRounds }
        guard !rounds.contains(where: { $0.id == round.id }) else { throw GameError.duplicateRound }
        guard round.isPossible(with: players) else { throw GameError.invalidRound }
        rounds.append(round)
        finishIfTargetReached(at: time)
        touch(at: time)
    }

    /// Replaces the round that has the same ID. This is permitted in every status.
    public mutating func correct(_ round: Round, at time: Date = Date()) throws {
        guard let index = rounds.firstIndex(where: { $0.id == round.id }) else {
            throw GameError.unknownRound
        }
        guard round.isPossible(with: players) else { throw GameError.invalidRound }
        rounds[index] = round
        finishIfTargetReached(at: time)
        touch(at: time)
    }

    public mutating func changePlayers(_ newPlayers: [PlayerID], at time: Date = Date()) throws {
        guard rounds.isEmpty else { throw GameError.playersFixed }
        var changed = self
        changed.players = newPlayers
        try changed.validate()
        changed.touch(at: time)
        self = changed
    }

    public mutating func pause(at time: Date = Date()) throws {
        guard status == .active else { throw GameError.notAllowedNow }
        status = .paused
        touch(at: time)
    }

    public mutating func resume(at time: Date = Date()) throws {
        guard status == .paused else { throw GameError.notAllowedNow }
        status = .active
        touch(at: time)
    }

    /// Ends a game before the target, or settles a game that `needsEndDecision`.
    public mutating func end(countingResult: Bool, at time: Date = Date()) throws {
        guard status.isInPlay || needsEndDecision else { throw GameError.notAllowedNow }
        guard !countingResult || !rounds.isEmpty else { throw GameError.notAllowedNow }
        status = countingResult ? .endedCounted : .endedNoResult
        endedAt = time.wholeSeconds
        touch(at: time)
    }

    public mutating func reopen(at time: Date = Date()) throws {
        guard needsEndDecision else { throw GameError.notAllowedNow }
        status = .active
        endedAt = nil
        touch(at: time)
    }

    private mutating func finishIfTargetReached(at time: Date) {
        guard status.isInPlay, isTargetReached else { return }
        status = .finished
        endedAt = time.wholeSeconds
    }

    private mutating func touch(at time: Date) {
        updatedAt = time.wholeSeconds
    }

    // MARK: Validation

    private func validate() throws {
        guard GameRules.allowedPlayers.contains(players.count), Set(players).count == players.count
        else { throw GameError.playerCount }
        guard GameRules.allowedTargets.contains(rules.target) else { throw GameError.invalidTarget }
        guard rounds.count <= GameRules.maximumRounds else { throw GameError.tooManyRounds }
        guard Set(rounds.map(\.id)).count == rounds.count else { throw GameError.duplicateRound }
        guard rounds.allSatisfy({ $0.isPossible(with: players) }) else { throw GameError.invalidRound }
    }
}

extension Game: Codable {
    private enum CodingKeys: String, CodingKey {
        case id, rules, players, rounds, status, startedAt, updatedAt, endedAt
    }

    /// Stored data is checked against the same rules as new data.
    public init(from decoder: any Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        id = try values.decode(UUID.self, forKey: .id)
        rules = try values.decode(GameRules.self, forKey: .rules)
        players = try values.decode([PlayerID].self, forKey: .players)
        rounds = try values.decode([Round].self, forKey: .rounds)
        status = try values.decode(GameStatus.self, forKey: .status)
        startedAt = try values.decode(Date.self, forKey: .startedAt)
        updatedAt = try values.decode(Date.self, forKey: .updatedAt)
        endedAt = try values.decodeIfPresent(Date.self, forKey: .endedAt)
        try validate()
    }
}

extension Date {
    /// Game files keep whole seconds, so a saved game is equal to the game in memory.
    fileprivate var wholeSeconds: Date {
        Date(timeIntervalSince1970: timeIntervalSince1970.rounded(.down))
    }
}
