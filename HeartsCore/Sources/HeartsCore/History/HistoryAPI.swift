import Foundation

/// The requests and replies of the history and merge routes, as `api/README.md` describes them.
struct HistoryAPI: Sendable {
    let baseURL: URL
    let transport: any APITransport

    /// The reply to a change of a game.
    struct Change: Decodable {
        struct Control: Decodable {
            let scorerNumber: Int
            let editCounter: Int
        }

        let game: RemoteGame
        /// Only for the phone that now controls a game in play.
        let control: Control?
    }

    private struct Single: Decodable {
        let game: RemoteGame
    }

    private struct Games: Decodable {
        let games: [Lossy<RemoteGame>]
    }

    private struct Versions: Decodable {
        struct Author: Decodable {
            let playerId: PlayerID?
            let you: Bool
        }

        struct Entry: Decodable {
            let id: String
            let number: Int
            let kind: String
            let side: Bool
            let current: Bool
            let createdAt: Date
            let author: Author
            let schemaVersion: Int
            let game: Game
        }

        let version: Int
        let deleted: Bool
        let versions: [Lossy<Entry>]
    }

    private struct MergeReply: Decodable {
        let merge: PlayerMerge
    }

    private struct Failure: Decodable {
        let error: String?
        let reason: String?
        let game: RemoteGame?
    }

    /// A version conflict carries the current game, which the caller keeps.
    struct Conflict: Error {
        let current: RemoteGame
    }

    private struct VersionBody: Encodable {
        let version: Int
        var deviceId: String?
    }

    private struct CorrectionBody: Encodable {
        let version: Int
        let schemaVersion: Int
        let game: Game
        let deviceId: String
    }

    func game(_ id: UUID) async throws -> RemoteGame {
        let reply: Single = try await send("GET", path(id), token: nil)
        return reply.game
    }

    func correct(_ game: Game, at version: Int, deviceID: String, token: String) async throws -> Change {
        let body = CorrectionBody(
            version: version, schemaVersion: GameFile.currentSchemaVersion, game: game, deviceId: deviceID)
        return try await send("POST", path(game.id) + "/corrections", body: body, token: token)
    }

    func delete(_ id: UUID, at version: Int, token: String) async throws -> Change {
        try await send("POST", path(id) + "/delete", body: VersionBody(version: version), token: token)
    }

    func restore(_ id: UUID, token: String) async throws -> Change {
        try await send("POST", path(id) + "/restore", body: [String: String](), token: token)
    }

    func use(
        _ versionID: String, of id: UUID, at version: Int, deviceID: String, token: String
    ) async throws -> Change {
        try await send(
            "POST", path(id) + "/versions/\(versionID)/use",
            body: VersionBody(version: version, deviceId: deviceID), token: token)
    }

    func versions(of id: UUID, token: String) async throws -> GameVersions {
        let reply: Versions = try await send("GET", path(id) + "/versions", token: token)
        let versions = reply.versions.compactMap(\.value)
            .filter { $0.schemaVersion == GameFile.currentSchemaVersion }
            .map {
                GameVersion(
                    id: $0.id, number: $0.number, kind: $0.kind, isSide: $0.side, isCurrent: $0.current,
                    createdAt: $0.createdAt, author: $0.author.playerId, isMine: $0.author.you, game: $0.game)
            }
        return GameVersions(version: reply.version, isDeleted: reply.deleted, versions: versions)
    }

    func deletedGames(token: String) async throws -> [RemoteGame] {
        let reply: Games = try await send("GET", "v1/deleted-games", token: token)
        return reply.games.compactMap(\.value)
    }

    func merge(_ from: PlayerID, into: PlayerID, token: String) async throws -> PlayerMerge {
        let reply: MergeReply = try await send(
            "POST", "v1/merges", body: ["from": from.rawValue, "into": into.rawValue], token: token)
        return reply.merge
    }

    func undo(_ mergeID: String, token: String) async throws {
        let _: MergeReply = try await send(
            "POST", "v1/merges/\(mergeID)/undo", body: [String: String](), token: token)
    }

    private func path(_ id: UUID) -> String {
        "v1/games/\(id.uuidString.lowercased())"
    }

    private func send<Reply: Decodable>(
        _ method: String, _ path: String, body: (any Encodable)? = nil, token: String?
    ) async throws -> Reply {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        var headers: [String: String] = [:]
        if let token { headers["Authorization"] = "Bearer \(token)" }
        var data: Data?
        if let body {
            headers["Content-Type"] = "application/json"
            data = try encoder.encode(body)
        }
        let response: APIResponse
        do {
            response = try await transport.send(
                APIRequest(method: method, url: baseURL.appending(path: path), headers: headers, body: data))
        } catch {
            throw HistoryError.unreachable
        }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        guard (200...201).contains(response.status) else {
            let failure = try? decoder.decode(Failure.self, from: response.body)
            if failure?.error == "version_conflict", let current = failure?.game {
                throw Conflict(current: current)
            }
            throw error(response.status, failure)
        }
        do {
            return try decoder.decode(Reply.self, from: response.body)
        } catch {
            throw HistoryError.server
        }
    }

    private func error(_ status: Int, _ failure: Failure?) -> HistoryError {
        switch (status, failure?.error) {
        case (401, _): .signedOut
        case (403, "blocked"): .blocked
        case (403, "not_admin"): .notAdmin
        case (404, "unknown_player"): .unknownPlayer
        case (404, _): .notFound
        case (409, "not_controller"): .notController
        case (409, "deleted"): .deleted
        case (409, "not_finished"): .notFinished
        case (409, "player_taken"): .playerTaken
        case (409, "player_merged"): .playerMerged
        case (409, "both_linked"): .bothLinked
        case (409, "later_merge"): .laterMerge
        case (413, _): .refused(reason: "too_large")
        case (422, _): .refused(reason: failure?.reason ?? failure?.error ?? "")
        case (429, _): .limited
        default: .server
        }
    }
}
