import Foundation
import HeartsCore

/// The routes of task 3.4 and the account link, as `api/README.md` describes them.
extension FakeServer {
    private struct Body: Decodable {
        var version: Int?
        var game: Game?
        var deviceId: String?
        var from: PlayerID?
        var into: PlayerID?
        var playerId: String?
    }

    func history(_ request: APIRequest) throws -> APIResponse {
        let parts = Array(request.url.pathComponents.drop { $0 != "v1" }.dropFirst())
        let token = request.headers["Authorization"].map { String($0.dropFirst("Bearer ".count)) }
        guard let token, sessions.contains(token) else { return failure(401, "unauthorized") }
        if blocked { return failure(403, "blocked") }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let body = request.body.flatMap { try? decoder.decode(Body.self, from: $0) } ?? Body()

        switch (request.method, parts.first ?? "", parts.count) {
        case ("GET", "account", 1):
            return account(token)
        case ("PUT", "account", 2):
            let player = body.playerId ?? ""
            guard players[player] != nil else { return failure(404, "unknown_player") }
            if links.contains(where: { $0.key != token && $0.value == player }) { return failure(409, "player_taken") }
            links[token] = player
            return account(token)
        case ("DELETE", "account", 2):
            links[token] = nil
            return account(token)
        case ("POST", "merges", 1):
            return merge(body.from!, into: body.into!)
        case ("POST", "merges", 3):
            guard let merge = merges.first(where: { $0.id == parts[1] }) else { return failure(404, "not_found") }
            if merges.contains(where: { $0.from == merge.into }) { return failure(409, "later_merge") }
            merges.removeAll { $0.id == merge.id }
            return answer(200, #"{"result":"undone","merge":\#(try json(merge))}"#)
        case ("GET", "deleted-games", 1):
            guard token == owner else { return failure(403, "not_admin") }
            let games = try deleted.sorted().map { try publicGame($0) }
            return answer(200, #"{"games":[\#(games.joined(separator: ","))]}"#)
        default:
            break
        }

        guard parts.count >= 3, parts[0] == "games" else { return failure(404, "not_found") }
        let id = parts[1].lowercased()
        guard controls[id] != nil else { return failure(404, "not_found") }
        let isDeleted = deleted.contains(id)
        switch parts[2] {
        case "versions" where parts.count == 3:
            return try list(versionsOf: id, for: token)
        case "versions":
            guard let index = Int(parts[3].dropFirst()), versions.indices.contains(index) else {
                return failure(404, "not_found")
            }
            if isDeleted { return failure(409, "deleted") }
            if body.version != controls[id]!.version { return try conflict(id) }
            let stored = current(UUID(uuidString: id)!)!
            if stored.status == .active && controls[id]!.deviceID != body.deviceId {
                return failure(409, "not_controller")
            }
            if !stored.rounds.isEmpty && stored.players != versions[index].game.players {
                return answer(422, #"{"error":"invalid_game","reason":"players_fixed"}"#)
            }
            return try change("used", id, to: versions[index].game, device: body.deviceId)
        case "corrections":
            if body.version != controls[id]!.version {
                append(body.game!, id, kind: "correction", side: true)
                return try conflict(id)
            }
            if isDeleted { return failure(409, "deleted") }
            if current(body.game!.id)!.status.isInPlayForTest { return failure(409, "not_finished") }
            return try change("corrected", id, to: body.game!, device: body.deviceId)
        case "delete":
            if body.version != controls[id]!.version { return try conflict(id) }
            deleted.insert(id)
            return try change("deleted", id, to: current(UUID(uuidString: id)!)!, device: nil)
        case "restore":
            guard token == owner else { return failure(403, "not_admin") }
            deleted.remove(id)
            return try change("restored", id, to: current(UUID(uuidString: id)!)!, device: nil)
        default:
            return failure(404, "not_found")
        }
    }

    private func failure(_ status: Int, _ error: String) -> APIResponse {
        answer(status, #"{"error":"\#(error)"}"#)
    }

    private func account(_ token: String) -> APIResponse {
        let player = links[token].map { "\"\($0)\"" } ?? "null"
        return answer(
            200, #"{"account":{"id":"a-\#(token)","provider":"google","displayName":"Test","playerId":\#(player)}}"#)
    }

    private func merge(_ from: PlayerID, into: PlayerID) -> APIResponse {
        guard players[from.rawValue] != nil, players[into.rawValue] != nil else {
            return failure(404, "unknown_player")
        }
        if merges.contains(where: { $0.from == from || $0.from == into }) { return failure(409, "player_merged") }
        let merge = PlayerMerge(id: "merge-\(merges.count + 1)", from: from, into: into)
        merges.append(merge)
        return answer(201, #"{"result":"merged","merge":\#((try? json(merge)) ?? "")}"#)
    }

    private func append(_ game: Game, _ id: String, kind: String, side: Bool) {
        versions.append(
            Version(
                gameID: id, number: latest(id) + 1, side: side, deviceID: "", scorerNumber: 0,
                editCounter: 0, game: game, kind: kind))
    }

    private func conflict(_ id: String) throws -> APIResponse {
        answer(409, #"{"error":"version_conflict","game":\#(try publicGame(id))}"#)
    }

    /// Every change is a new current version and raises the scorer number.
    private func change(_ result: String, _ id: String, to game: Game, device: String?) throws -> APIResponse {
        let inPlay = game.status.isInPlayForTest && result != "deleted"
        if inPlay && device == nil { return answer(422, #"{"error":"invalid_game","reason":"device_id"}"#) }
        append(game, id, kind: result == "used" ? "use" : result, side: false)
        controls[id]!.version = latest(id)
        controls[id]!.scorerNumber += 1
        controls[id]!.deviceID = inPlay ? device! : ""
        let control =
            inPlay
            ? #","control":{"scorerNumber":\#(controls[id]!.scorerNumber),"editCounter":\#(controls[id]!.editCounter)}"#
            : ""
        return answer(200, #"{"result":"\#(result)","game":\#(try publicGame(id))\#(control)}"#)
    }

    private func list(versionsOf id: String, for token: String) throws -> APIResponse {
        let current = controls[id]!.version
        let entries = try versions.enumerated().filter { $0.element.gameID == id }.reversed().map {
            index, version in
            let author = links[token].map { "\"\($0)\"" } ?? "null"
            return #"{"id":"v\#(index)","number":\#(version.number),"kind":"\#(version.kind)","side":\#(version.side),"current":\#(version.number == current),"createdAt":"2026-12-23T10:00:00Z","author":{"playerId":\#(author),"you":true},"schemaVersion":1,"game":\#(try json(version.game))}"#
        }
        return answer(
            200,
            #"{"version":\#(current),"deleted":\#(deleted.contains(id)),"canRestore":\#(token == owner),"versions":[\#(entries.joined(separator: ","))]}"#
        )
    }
}

extension GameStatus {
    var isInPlayForTest: Bool { self == .active || self == .paused }
}
