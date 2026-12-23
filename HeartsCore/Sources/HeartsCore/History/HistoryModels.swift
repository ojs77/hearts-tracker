import Foundation

/// The game as the server holds it now. A change names this version.
public struct ServerGame: Equatable, Sendable {
    public let version: Int
    public let game: Game
}

/// One stored version of a game.
public struct GameVersion: Equatable, Sendable, Identifiable {
    public let id: String
    public let number: Int
    /// `upload`, `correction`, `delete`, `restore` or `use`.
    public let kind: String
    /// An upload or correction that was kept apart and did not change the game.
    public let isSide: Bool
    public let isCurrent: Bool
    public let createdAt: Date
    public let author: PlayerID?
    public let isMine: Bool
    public let game: Game
}

public struct GameVersions: Equatable, Sendable {
    /// The current version of the game.
    public let version: Int
    public let isDeleted: Bool
    /// Newest first.
    public let versions: [GameVersion]
}
