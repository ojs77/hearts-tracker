import Foundation

/// The body of one upload, as `api/README.md` describes it.
struct GameUpload: Encodable, Sendable {
    let deviceId: String
    let scorerNumber: Int
    let editCounter: Int
    let schemaVersion: Int
    let game: Game
    let players: [Player]

    init(_ file: GameFile, deviceID: String, roster: PlayerRoster) {
        deviceId = deviceID
        scorerNumber = file.scorerNumber
        editCounter = file.editCounter
        schemaVersion = file.schemaVersion
        game = file.game
        players = roster.players.filter { file.game.players.contains($0.id) }.map(\.published)
    }
}

extension Player {
    /// Names are public. An earlier build let a name hold "@", so nothing from there on is sent.
    fileprivate var published: Player {
        guard name.contains("@") else { return self }
        let start = name.prefix { $0 != "@" }.trimmingCharacters(in: .whitespacesAndNewlines)
        return Player(id: id, name: start.isEmpty ? "Player" : start, isRegular: isRegular)
    }
}

/// What the server answered to an upload.
enum UploadReply {
    /// The server has the upload, as the current game or as a side version.
    case saved(current: RemoteGame?, keptAside: Bool)
    /// Kept aside only because the server gave this phone the game anew and the reply was lost.
    case oldNumber(current: RemoteGame, ScorerNumbers)
    case refused(reason: String)
    case unauthorized
    case blocked
    case limited(seconds: Int, allRequests: Bool)
    case fault
}

/// What the server holds for the controlling phone.
struct ScorerNumbers: Decodable, Sendable {
    let scorerNumber: Int
    let editCounter: Int
}

/// One game of the public list.
struct RemoteGame: Decodable, Sendable {
    let version: Int
    let schemaVersion: Int
    let game: Game
}

/// A record that may be bad.
struct Lossy<Value: Decodable>: Decodable {
    let value: Value?

    init(from decoder: any Decoder) {
        value = try? Value(from: decoder)
    }
}

/// The public list. A bad record is skipped and the others are kept.
struct PublicData: Decodable {
    let games: [RemoteGame]
    let players: [Player]
    let deletedGameIDs: [UUID]
    let merges: [PlayerMerge]

    private enum CodingKeys: String, CodingKey {
        case games, players, deletedGameIds, merges
    }

    init(from decoder: any Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        games = try values.decode([Lossy<RemoteGame>].self, forKey: .games).compactMap(\.value)
            .filter { $0.schemaVersion == GameFile.currentSchemaVersion }
        players = try values.decode([Lossy<Player>].self, forKey: .players).compactMap(\.value)
            .filter { !$0.name.isEmpty && $0.name.count <= PlayerRoster.maximumNameLength }
        // Absent when no game is deleted.
        deletedGameIDs = (try values.decodeIfPresent([String].self, forKey: .deletedGameIds) ?? [])
            .compactMap { UUID(uuidString: $0) }
        merges = (try values.decodeIfPresent([Lossy<PlayerMerge>].self, forKey: .merges) ?? [])
            .compactMap(\.value)
    }
}

enum DownloadReply {
    case data(PublicData)
    case limited(seconds: Int)
    case fault
}

/// The requests and replies of the server's game routes. Both calls throw only when no reply arrives.
struct SyncAPI: Sendable {
    let baseURL: URL
    let transport: any APITransport

    private static let savedResults: Set<String> = ["created", "accepted", "unchanged", "sideVersion"]
    private static let defaultWait = 60

    private struct Reply: Decodable {
        let result: String?
        let error: String?
        let reason: String?
        let controls: Bool?
    }

    /// The current game in the reply to an upload.
    private struct Current: Decodable {
        let game: RemoteGame
    }

    private struct Numbered: Decodable {
        let game: ScorerNumbers
    }

    func upload(_ upload: GameUpload, token: String) async throws -> UploadReply {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        guard let body = try? encoder.encode(upload) else { return .fault }
        let id = upload.game.id.uuidString.lowercased()
        let response = try await transport.send(
            APIRequest(
                method: "PUT", url: baseURL.appending(path: "v1/games/\(id)"),
                headers: ["Authorization": "Bearer \(token)", "Content-Type": "application/json"],
                body: body))
        let reply = try? JSONDecoder().decode(Reply.self, from: response.body)
        switch (response.status, reply?.error) {
        case (200, _), (201, _):
            // A reply that is not from the API must not count as saved.
            guard Self.savedResults.contains(reply?.result ?? "") else { return .fault }
            let decoder = JSONDecoder()
            decoder.dateDecodingStrategy = .iso8601
            let current = (try? decoder.decode(Current.self, from: response.body))?.game
            if reply?.controls == true, let current,
                let numbers = (try? decoder.decode(Numbered.self, from: response.body))?.game
            {
                return .oldNumber(current: current, numbers)
            }
            return .saved(current: current, keptAside: reply?.result == "sideVersion")
        case (401, _): return .unauthorized
        case (403, "blocked"): return .blocked
        case (413, _): return .refused(reason: "too_large")
        case (422, "invalid_game"): return .refused(reason: reply?.reason ?? "")
        case (429, let error):
            return .limited(seconds: wait(response), allRequests: error != "write_limit")
        default: return .fault
        }
    }

    /// Public: no token is sent.
    func download() async throws -> DownloadReply {
        let response = try await transport.send(
            APIRequest(method: "GET", url: baseURL.appending(path: "v1/games")))
        if response.status == 429 { return .limited(seconds: wait(response)) }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        guard response.status == 200, let data = try? decoder.decode(PublicData.self, from: response.body)
        else { return .fault }
        return .data(data)
    }

    private func wait(_ response: APIResponse) -> Int {
        max(1, response.header("retry-after").flatMap { Int($0) } ?? Self.defaultWait)
    }
}
