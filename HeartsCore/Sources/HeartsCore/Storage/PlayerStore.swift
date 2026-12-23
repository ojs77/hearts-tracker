import Foundation

/// The only writer of the player file. It saves over no file that it cannot read.
public actor PlayerStore {
    private static let currentSchemaVersion = 1

    private struct Document: Codable {
        let schemaVersion: Int
        let roster: PlayerRoster
    }

    private struct Header: Decodable {
        let schemaVersion: Int
    }

    public nonisolated let url: URL
    private let writer = AtomicFileWriter()

    public init(url: URL) {
        self.url = url
    }

    /// A phone without a player file has no players yet.
    public func load() throws(GameFileProblem) -> PlayerRoster {
        guard FileManager.default.fileExists(atPath: url.path) else { return PlayerRoster() }
        guard let data = try? Data(contentsOf: url),
            let header = try? JSONDecoder().decode(Header.self, from: data)
        else { throw .damaged }
        guard header.schemaVersion <= Self.currentSchemaVersion else {
            throw .newerSchema(header.schemaVersion)
        }
        guard let document = try? JSONDecoder().decode(Document.self, from: data) else {
            throw .damaged
        }
        return document.roster
    }

    /// Adds the players of the server that this phone does not know, and takes its list of merges.
    public func merge(_ downloaded: [Player], merges: [PlayerMerge]) throws {
        var roster = try load()
        let added = roster.merge(downloaded)
        if roster.setMerges(merges) || added { try save(roster) }
    }

    /// Adds the players of one game. Its reply has no list of merges to take, so the merges stay.
    public func add(_ downloaded: [Player]) throws {
        var roster = try load()
        if roster.merge(downloaded) { try save(roster) }
    }

    public func save(_ roster: PlayerRoster) throws {
        _ = try load()
        try FileManager.default.createDirectory(
            at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        let document = Document(schemaVersion: Self.currentSchemaVersion, roster: roster)
        try writer.write(JSONEncoder().encode(document), to: url)
    }
}
