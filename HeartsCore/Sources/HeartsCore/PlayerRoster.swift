import Foundation

/// A player is only a name. Games refer to the ID.
public struct Player: Equatable, Sendable, Codable, Identifiable {
    public let id: PlayerID
    public let name: String
    /// A removed player is not offered for new games. Old games still show the name.
    public internal(set) var isRegular: Bool
}

public enum PlayerError: Error, Equatable, Sendable {
    case emptyName
    case nameTooLong
    /// Names are public, so a name must not look like an email address.
    case nameHasAtSign
    case duplicateName
    case tooManyRegulars
}

/// The players that are known on this phone, and the limits on them.
public struct PlayerRoster: Equatable, Sendable, Codable {
    public static let maximumRegulars = 10
    public static let maximumNameLength = 20

    public private(set) var players: [Player]
    /// Optional, so that older files still load.
    private var mergeList: [PlayerMerge]?

    public var merges: [PlayerMerge] { mergeList ?? [] }

    public init() {
        players = []
    }

    /// A merged player is not offered for new games.
    public var regulars: [Player] { unmerged.filter(\.isRegular) }

    /// The players that do not count as another player.
    public var unmerged: [Player] {
        let merged = Set(merges.map(\.from))
        return players.filter { !merged.contains($0.id) }
    }

    public func survivor(of id: PlayerID) -> PlayerID {
        MergeMap(merges).survivor(of: id)
    }

    /// The merge that this game speaks against: both of its players sat in it.
    public func conflict(in game: Game) -> PlayerMerge? {
        let map = MergeMap(merges)
        return merges.first { merge in
            game.players.contains(merge.from)
                && game.players.contains { $0 != merge.from && map.survivor(of: $0) == map.survivor(of: merge.from) }
        }
    }

    /// The list of the server is complete: a merge that is not in it does not apply.
    /// - Returns: `true` when the list changed.
    @discardableResult
    public mutating func setMerges(_ merges: [PlayerMerge]) -> Bool {
        guard merges != self.merges else { return false }
        mergeList = merges
        return true
    }

    public mutating func add(_ merge: PlayerMerge) {
        if !merges.contains(merge) { mergeList = merges + [merge] }
    }

    public mutating func remove(_ merge: PlayerMerge) {
        mergeList = merges.filter { $0.id != merge.id }
    }

    public func name(of id: PlayerID) -> String? {
        players.first { $0.id == id }?.name
    }

    /// A removed player who has the same name is taken back, with the same ID.
    @discardableResult
    public mutating func add(name: String) throws -> Player {
        let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { throw PlayerError.emptyName }
        guard name.count <= Self.maximumNameLength else { throw PlayerError.nameTooLong }
        guard !name.contains("@") else { throw PlayerError.nameHasAtSign }
        // Two phones can each have added this name, so there can be more than one.
        let merged = Set(merges.map(\.from))
        let same = players.indices.filter {
            !merged.contains(players[$0].id) && players[$0].name.lowercased() == name.lowercased()
        }
        if same.contains(where: { players[$0].isRegular }) { throw PlayerError.duplicateName }
        let existing = same.first
        guard regulars.count < Self.maximumRegulars else { throw PlayerError.tooManyRegulars }
        if let existing {
            players[existing].isRegular = true
            return players[existing]
        }
        let player = Player(
            id: PlayerID(UUID().uuidString.lowercased()), name: name, isRegular: true)
        players.append(player)
        return player
    }

    /// Adds downloaded players. A known player is left as it is, and no player is removed.
    /// A new player is offered for games only if the name is free and the list has room.
    /// - Returns: `true` when a player was added.
    @discardableResult
    public mutating func merge(_ downloaded: [Player]) -> Bool {
        var added = false
        for var player in downloaded where !players.contains(where: { $0.id == player.id }) {
            let isTaken = regulars.contains { $0.name.lowercased() == player.name.lowercased() }
            if isTaken || regulars.count >= Self.maximumRegulars { player.isRegular = false }
            players.append(player)
            added = true
        }
        return added
    }

    public mutating func retire(_ id: PlayerID) {
        guard let index = players.firstIndex(where: { $0.id == id }) else { return }
        players[index].isRegular = false
    }
}
