import Foundation
import HeartsCore
import XCTest

/// A clock that a test can move.
final class TestClock: @unchecked Sendable {
    var time = Date(timeIntervalSince1970: 1_800_000_000)
}

final class PhoneTokens: SessionTokenStore, @unchecked Sendable {
    var token: String?

    init(_ token: String?) { self.token = token }

    func load() throws -> String? { token }
    func save(_ token: String) throws { self.token = token }
    func delete() throws { token = nil }
}

/// Keeps games as `api/README.md` says the Worker does.
actor FakeServer: APITransport {
    struct Version {
        let gameID: String
        let number: Int
        let side: Bool
        let deviceID: String
        let scorerNumber: Int
        let editCounter: Int
        let game: Game
        var kind = "upload"
    }

    struct Control {
        var version: Int
        var deviceID: String
        var scorerNumber: Int
        var editCounter: Int
    }

    var deleted: Set<String> = []
    var merges: [PlayerMerge] = []
    var links: [String: String] = [:]
    /// The session of the owner, who can restore.
    let owner = "session-1"

    // Claim and take-over (`LiveSupport.swift`).
    var claims: [String: FakeClaim] = [:]
    var seconds: TimeInterval = 0
    var cuts: [String: Bool] = [:]

    var versions: [Version] = []
    var controls: [String: Control] = [:]
    var players: [String: Player] = [:]
    private(set) var requests: [APIRequest] = []

    var sessions: Set<String> = ["session-1", "session-2"]
    var blocked = false
    private var offline = false
    private var lostReplies = 0
    private var fault: (status: Int, body: String, headers: [String: String])?
    private var faultingGame: String?
    private var beforeReply: (@Sendable () async throws -> Void)?
    private var extraRecords: [String] = []

    // MARK: Set up

    func goOffline(_ value: Bool = true) { offline = value }
    func loseReplies(_ count: Int) { lostReplies = count }
    func block(_ value: Bool = true) { blocked = value }
    func endSessions() { sessions = [] }
    func openSession(_ token: String) { sessions.insert(token) }
    func refuseUploads(_ status: Int, _ body: String, headers: [String: String] = [:]) {
        fault = (status, body, headers)
    }
    func fail(game id: UUID) { faultingGame = id.uuidString.lowercased() }
    func acceptUploads() {
        fault = nil
        faultingGame = nil
    }
    /// Runs once, after the server saved an upload and before the phone has the reply.
    func beforeNextReply(_ action: @escaping @Sendable () async throws -> Void) { beforeReply = action }
    func addBadRecord(_ json: String) { extraRecords.append(json) }

    /// Task 3.4: a merge changes no game and no player record.
    func addMerge(_ from: PlayerID, into: PlayerID) {
        merges.append(PlayerMerge(id: "merge-\(merges.count + 1)", from: from, into: into))
    }

    /// A newer current version, as a correction on the server makes it.
    func replaceCurrent(_ game: Game) {
        let id = game.id.uuidString.lowercased()
        let number = latest(id) + 1
        versions.append(
            Version(
                gameID: id, number: number, side: false, deviceID: "server-device", scorerNumber: 0,
                editCounter: 0, game: game))
        controls[id]?.version = number
    }

    /// Task 3.4: a correction is a new current version and takes control from the scorer.
    func correct(_ game: Game) {
        replaceCurrent(game)
        controls[game.id.uuidString.lowercased()]?.scorerNumber += 1
    }

    /// Task 3.4: delete and restore are versions too.
    func delete(_ id: UUID) {
        correct(current(id)!)
        deleted.insert(id.uuidString.lowercased())
    }

    func restore(_ id: UUID) {
        deleted.remove(id.uuidString.lowercased())
        correct(current(id)!)
    }

    // MARK: Questions

    func current(_ id: UUID) -> Game? {
        let key = id.uuidString.lowercased()
        guard let control = controls[key] else { return nil }
        return versions.first { $0.gameID == key && $0.number == control.version }?.game
    }

    /// Every round that any version of the game holds.
    func storedRounds(_ id: UUID) -> Set<UUID> {
        let key = id.uuidString.lowercased()
        return Set(versions.filter { $0.gameID == key }.flatMap { $0.game.rounds.map(\.id) })
    }

    func versionCount(_ id: UUID) -> Int {
        versions.filter { $0.gameID == id.uuidString.lowercased() }.count
    }

    func sideCount(_ id: UUID) -> Int {
        versions.filter { $0.gameID == id.uuidString.lowercased() && $0.side }.count
    }

    var uploads: [APIRequest] { requests.filter { $0.method == "PUT" } }
    var downloads: [APIRequest] { requests.filter { $0.method == "GET" } }

    // MARK: HTTP

    func send(_ request: APIRequest) async throws -> APIResponse {
        requests.append(request)
        if offline { throw URLError(.notConnectedToInternet) }
        if let reply = try live(request) { return reply }
        let reply: APIResponse
        if request.method == "GET", request.url.path.hasSuffix("/v1/games") {
            reply = try list()
        } else if request.method == "PUT", request.url.path.contains("/v1/games/") {
            reply = try upload(request)
        } else {
            reply = try history(request)
        }
        if let action = beforeReply, request.method == "PUT" {
            beforeReply = nil
            try await action()
        }
        if lostReplies > 0, request.method == "PUT" {
            lostReplies -= 1
            throw URLError(.networkConnectionLost)
        }
        return reply
    }

    func answer(_ status: Int, _ body: String, _ headers: [String: String] = [:]) -> APIResponse {
        APIResponse(status: status, body: Data(body.utf8), headers: headers)
    }

    func latest(_ id: String) -> Int {
        versions.filter { $0.gameID == id }.map(\.number).max() ?? 0
    }

    struct Upload: Decodable {
        let deviceId: String
        let scorerNumber: Int
        let editCounter: Int
        let schemaVersion: Int
        let game: Game
        let players: [Player]
    }

    func upload(_ request: APIRequest) throws -> APIResponse {
        guard let token = request.headers["Authorization"]?.dropFirst("Bearer ".count),
            sessions.contains(String(token))
        else { return answer(401, #"{"error":"unauthorized"}"#) }
        if blocked { return answer(403, #"{"error":"blocked"}"#) }
        // The path ends with the game ID, or with `handover` after it.
        let path = request.url.pathComponents
        let id = (path.last == "handover" ? path[path.count - 2] : request.url.lastPathComponent).lowercased()
        if let fault, faultingGame == nil { return answer(fault.status, fault.body, fault.headers) }
        if faultingGame == id { return answer(500, "") }

        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        guard let body = request.body, let upload = try? decoder.decode(Upload.self, from: body),
            upload.schemaVersion == 1, upload.game.id.uuidString.lowercased() == id
        else { return refusal("body") }
        guard upload.deviceId.count >= 8, upload.deviceId.count <= 64,
            upload.deviceId.allSatisfy({ $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "-") })
        else { return refusal("device_id") }
        for player in upload.players {
            guard !player.name.contains("@"), (1...20).contains(player.name.count) else {
                return refusal("player_name")
            }
        }
        let sent = Set(upload.players.map(\.id.rawValue))
        guard upload.game.players.allSatisfy({
            sent.contains($0.rawValue) || players[$0.rawValue] != nil
        }) else { return refusal("unknown_player") }

        let known = versions.first {
            $0.gameID == id && $0.deviceID == upload.deviceId && $0.scorerNumber == upload.scorerNumber
                && $0.editCounter == upload.editCounter && $0.game == upload.game
        }
        if let known { return try saved(known.side ? "sideVersion" : "unchanged", id, 200, from: upload.deviceId) }

        let control = controls[id]
        var result = "created"
        if let control {
            if upload.deviceId != control.deviceID || upload.scorerNumber != control.scorerNumber {
                result = "sideVersion"
            } else if upload.editCounter > control.editCounter {
                result = "accepted"
                let old = current(upload.game.id)!
                if !old.rounds.isEmpty, old.players != upload.game.players { return refusal("players_fixed") }
            } else {
                return try saved("unchanged", id, 200, from: upload.deviceId)
            }
        }
        for player in upload.players where players[player.id.rawValue] == nil {
            players[player.id.rawValue] = player
        }
        let number = latest(id) + 1
        versions.append(
            Version(
                gameID: id, number: number, side: result == "sideVersion", deviceID: upload.deviceId,
                scorerNumber: upload.scorerNumber, editCounter: upload.editCounter, game: upload.game))
        if result == "created" {
            controls[id] = Control(
                version: number, deviceID: upload.deviceId, scorerNumber: upload.scorerNumber,
                editCounter: upload.editCounter)
        } else if result == "accepted" {
            controls[id]?.version = number
            controls[id]?.editCounter = upload.editCounter
        }
        return try saved(result, id, result == "created" ? 201 : 200, from: upload.deviceId)
    }

    private func refusal(_ reason: String) -> APIResponse {
        answer(422, #"{"error":"invalid_game","reason":"\#(reason)"}"#)
    }

    func json<Value: Encodable>(_ value: Value) throws -> String {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        return String(decoding: try encoder.encode(value), as: UTF8.self)
    }

    func publicGame(_ id: String) throws -> String {
        let control = controls[id]!
        let game = versions.first { $0.gameID == id && $0.number == control.version }!.game
        return #"{"id":"\#(game.id.uuidString)","version":\#(control.version),"schemaVersion":1,"game":\#(try json(game))}"#
    }

    private func saved(_ result: String, _ id: String, _ status: Int, from device: String) throws -> APIResponse {
        let control = controls[id]!
        var game = try publicGame(id)
        game.removeLast()
        game += #","scorerNumber":\#(control.scorerNumber),"editCounter":\#(control.editCounter)}"#
        // Tells a controlling phone that its upload was kept aside only for an old scorer number.
        let yours = result == "sideVersion" && control.deviceID == device ? #","controls":true"# : ""
        return answer(status, #"{"result":"\#(result)","game":\#(game),"versionId":"v"\#(yours)}"#)
    }

    private func list() throws -> APIResponse {
        let games = try controls.keys.sorted().filter { !deleted.contains($0) }.map { try publicGame($0) }
            + extraRecords
        let gone = deleted.isEmpty ? "" : #","deletedGameIds":["\#(deleted.sorted().joined(separator: #"",""#))"]"#
        let records = try players.values.sorted { $0.id.rawValue < $1.id.rawValue }.map { try json($0) }
        let merged = merges.isEmpty ? "" : ",\"merges\":" + (try json(merges))
        return answer(
            200,
            #"{"games":[\#(games.joined(separator: ","))],"players":[\#(records.joined(separator: ","))]\#(gone)\#(merged)}"#)
    }
}

/// One simulated phone: its own folder, and the same server for all.
struct Phone {
    let folder: URL
    let server: FakeServer
    let tokens: PhoneTokens
    let clock: TestClock
    let games: GameStore
    let players: PlayerStore
    let device: DeviceIDStore
    let sync: SyncEngine
    let live: LiveEngine

    init(
        _ server: FakeServer, folder: URL? = nil, token: String? = "session-1", clock: TestClock = TestClock()
    ) {
        let folder =
            folder ?? FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        self.folder = folder
        self.server = server
        self.clock = clock
        tokens = PhoneTokens(token)
        games = GameStore(directory: folder.appendingPathComponent("Games"))
        players = PlayerStore(url: folder.appendingPathComponent("players.json"))
        device = DeviceIDStore(url: folder.appendingPathComponent("device-id"))
        sync = SyncEngine(
            baseURL: URL(string: "https://api.example.com")!, transport: server, tokens: tokens,
            games: games, players: players, device: device, now: { clock.time })
        live = LiveEngine(
            baseURL: URL(string: "https://api.example.com")!, transport: server, tokens: tokens,
            games: games, players: players, device: device, now: { clock.time })
    }

    /// The app was stopped and opened again: only the files and the Keychain remain.
    func restarted() -> Phone {
        Phone(server, folder: folder, token: tokens.token, clock: clock)
    }

    /// The IDs of these names, adding the players that this phone does not have.
    func seat(_ names: [String]) async throws -> [PlayerID] {
        var roster = try await players.load()
        let ids = try names.map { name in
            try roster.regulars.first { $0.name == name }?.id ?? roster.add(name: name).id
        }
        try await players.save(roster)
        return ids
    }

    func startGame(_ names: [String] = ["Ann", "Ben", "Cat", "Dan"], rounds: Int = 0) async throws -> Game {
        var game = try Game(players: try await seat(names))
        for _ in 0..<rounds { try game.add(roundOf(game)) }
        try await games.save(game)
        return game
    }

    /// Changes the saved game, as the scorer does.
    @discardableResult
    func change(_ id: UUID, _ apply: (inout Game) throws -> Void) async throws -> Game {
        var game = try await games.load(id).game
        try apply(&game)
        try await games.save(game)
        return game
    }

    @discardableResult
    func addRound(_ id: UUID) async throws -> Game {
        try await change(id) { try $0.add(roundOf($0)) }
    }

    func file(_ id: UUID) async throws -> GameFile {
        try await games.load(id)
    }

    func waiting() async throws -> Int {
        try await games.loadAll().unsent.count
    }

    func names() async throws -> [String] {
        try await players.load().players.map(\.name).sorted()
    }
}

func roundOf(_ game: Game) -> Round {
    Round(hearts: [game.players[0]: 6, game.players[1]: 7], queenHolder: game.players[2])
}
