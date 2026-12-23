import Foundation

/// A copy of every game that the server does not have, made to be kept outside the app.
///
/// A new field must be optional. Then this app can read a newer export of the same format,
/// and a newer app can read an older one.
public struct GameExport: Equatable, Sendable, Codable {
    public static let currentFormatVersion = 1

    public let formatVersion: Int
    public let exportedAt: Date
    public let games: [GameFile]
    /// All player records, also removed ones: a game holds only player IDs.
    /// Absent when the export was made without them, or when the player file cannot be read.
    public let players: [Player]?
    /// Files that the app cannot use. Their bytes are kept so that nothing is lost.
    public let unreadable: [ExportedUnreadableFile]

    /// An export without player records.
    public init(unsentFrom library: GameLibrary, at time: Date = Date()) {
        self.init(library, players: nil, unreadableFiles: library.unreadable.map(\.url), at: time)
    }

    public init(
        unsentFrom library: GameLibrary, playerStore: PlayerStore, at time: Date = Date()
    ) async {
        var unreadableFiles = library.unreadable.map(\.url)
        var players: [Player]?
        do {
            players = try await playerStore.load().players
        } catch {
            unreadableFiles.append(playerStore.url)
        }
        self.init(library, players: players, unreadableFiles: unreadableFiles, at: time)
    }

    private init(_ library: GameLibrary, players: [Player]?, unreadableFiles: [URL], at time: Date) {
        formatVersion = Self.currentFormatVersion
        // The export keeps whole seconds, so that it is equal to itself when it is read back.
        exportedAt = Date(timeIntervalSince1970: time.timeIntervalSince1970.rounded(.down))
        games = library.unsent
        self.players = players
        unreadable = unreadableFiles.map { url in
            ExportedUnreadableFile(name: url.lastPathComponent, contents: try? Data(contentsOf: url))
        }
    }
}

public struct ExportedUnreadableFile: Equatable, Sendable, Codable {
    public let name: String
    /// Absent when the phone cannot read the bytes at all.
    public let contents: Data?
}

extension GameLibrary {
    /// The games that are not uploaded.
    public var unsent: [GameFile] { files.filter(\.isWaitingForUpload) }
}
