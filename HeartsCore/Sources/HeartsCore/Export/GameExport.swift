import Foundation

/// A copy of every game that the server does not have, made to be kept outside the app.
///
/// A new field (for example player names) must be optional. Then this app can read a newer export
/// of the same format, and a newer app can read an older one.
public struct GameExport: Equatable, Sendable, Codable {
    public static let currentFormatVersion = 1

    public let formatVersion: Int
    public let exportedAt: Date
    public let games: [GameFile]
    /// Files that the app cannot use. Their bytes are kept so that nothing is lost.
    public let unreadable: [ExportedUnreadableFile]

    public init(unsentFrom library: GameLibrary, at time: Date = Date()) {
        formatVersion = Self.currentFormatVersion
        // The export keeps whole seconds, so that it is equal to itself when it is read back.
        exportedAt = Date(timeIntervalSince1970: time.timeIntervalSince1970.rounded(.down))
        games = library.unsent
        unreadable = library.unreadable.map { file in
            ExportedUnreadableFile(
                name: file.url.lastPathComponent, contents: try? Data(contentsOf: file.url))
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
