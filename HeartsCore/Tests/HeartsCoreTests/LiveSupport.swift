import Foundation
import HeartsCore

struct FakeClaim {
    var id: String
    var deviceID: String
    var askedAt: TimeInterval
    var granted: Bool
}

/// The claim and take-over routes, as `api/README.md` describes them.
extension FakeServer {
    /// Time passes on the server.
    func pass(_ time: TimeInterval) { seconds += time }

    /// The connection drops for the next requests to this route, until `mend`.
    /// - Parameter afterTheServer: The server does the work, and only the reply is lost.
    func cut(_ route: String, afterTheServer: Bool = false) { cuts[route] = afterTheServer }
    func mend() { cuts = [:] }

    func controller(_ id: UUID) -> String? { controls[id.uuidString.lowercased()]?.deviceID }

    /// The routes that this file adds, and the single game. `nil` for every other request.
    func live(_ request: APIRequest) throws -> APIResponse? {
        let parts = Array(request.url.pathComponents.drop { $0 != "games" }.dropFirst())
        guard let id = parts.first?.lowercased() else { return nil }
        let route = parts.count > 1 ? parts[1] : "game"
        if parts.count == 1 && request.method != "GET" { return nil }
        // The other routes of a game are in `FakeHistory.swift`.
        guard ["game", "control", "claim", "handover"].contains(route) else { return nil }
        if cuts[route] == false { throw URLError(.networkConnectionLost) }
        let reply = try serve(route, id, request)
        if cuts[route] == true { throw URLError(.networkConnectionLost) }
        return reply
    }

    private func serve(_ route: String, _ id: String, _ request: APIRequest) throws -> APIResponse {
        if route != "game" {
            guard let token = request.headers["Authorization"]?.dropFirst("Bearer ".count),
                sessions.contains(String(token))
            else { return answer(401, #"{"error":"unauthorized"}"#) }
        }
        guard let control = controls[id] else { return answer(404, #"{"error":"not_found"}"#) }
        let game = versions.first { $0.gameID == id && $0.number == control.version }!.game
        let device = URLComponents(url: request.url, resolvingAgainstBaseURL: false)?
            .queryItems?.first { $0.name == "deviceId" }?.value
        let pending = claims[id].flatMap { !$0.granted && seconds - $0.askedAt <= 15 ? $0 : nil }

        switch (request.method, route) {
        case ("GET", "game"):
            guard !deleted.contains(id) else { return answer(404, #"{"error":"not_found"}"#) }
            let records = try players.values.filter { game.players.contains($0.id) }.map { try json($0) }
            return answer(200, #"{"game":\#(try publicGame(id)),"players":[\#(records.joined(separator: ","))]}"#)
        case ("GET", "control"):
            if pending?.deviceID == device { claims[id]?.askedAt = seconds }
            let claim = pending.map {
                #"{"id":"\#($0.id)","playerId":null,"yours":\#($0.deviceID == device)}"#
            }
            return answer(
                200,
                #"{"controls":\#(control.deviceID == device),"status":"\#(game.status.rawValue)","version":\#(control.version),"scorer":{"playerId":null},"claim":\#(claim ?? "null")}"#
            )
        case ("DELETE", "claim"):
            if pending?.deviceID == device { claims[id] = nil }
            return answer(200, #"{"result":"cancelled"}"#)
        case ("POST", "claim"):
            let asked = try JSONDecoder().decode([String: String].self, from: request.body!)["deviceId"]!
            guard game.status == .active || game.status == .paused else {
                return answer(409, #"{"error":"not_in_play"}"#)
            }
            if control.deviceID != asked && game.status == .paused { give(id, to: asked, claim: UUID().uuidString) }
            if controls[id]!.deviceID == asked {
                let now = controls[id]!
                return answer(
                    200,
                    #"{"result":"granted","game":\#(try publicGame(id)),"control":{"scorerNumber":\#(now.scorerNumber),"editCounter":\#(now.editCounter)}}"#
                )
            }
            if let pending, pending.deviceID != asked { return answer(409, #"{"error":"claim_pending"}"#) }
            let claim = pending?.id ?? UUID().uuidString
            claims[id] = FakeClaim(id: claim, deviceID: asked, askedAt: seconds, granted: false)
            return answer(200, #"{"result":"waiting","game":\#(try publicGame(id)),"claim":{"id":"\#(claim)"}}"#)
        case ("POST", "handover"):
            let claimID = try JSONDecoder().decode(ClaimID.self, from: request.body!).claimId
            let decoder = JSONDecoder()
            decoder.dateDecodingStrategy = .iso8601
            let sent = try decoder.decode(Upload.self, from: request.body!)
            let handed = #"{"result":"handedOver","game":"#
            if let claim = claims[id], claim.id == claimID, claim.granted, claim.deviceID != sent.deviceId {
                // What the first send did not hold is kept as a side version.
                let saved = try upload(request)
                guard saved.status == 200 else { return saved }
                let isAside = String(decoding: saved.body, as: UTF8.self).contains(#""result":"sideVersion""#)
                let aside = isAside ? #","keptAside":true"# : ""
                return answer(200, handed + (try publicGame(id)) + aside + "}")
            }
            guard sent.deviceId == control.deviceID, sent.scorerNumber == control.scorerNumber else {
                return try upload(request)
            }
            guard let pending, pending.id == claimID else { return answer(409, #"{"error":"no_claim"}"#) }
            for player in sent.players where players[player.id.rawValue] == nil {
                players[player.id.rawValue] = player
            }
            let number = latest(id) + 1
            versions.append(
                Version(
                    gameID: id, number: number, side: false, deviceID: sent.deviceId,
                    scorerNumber: sent.scorerNumber, editCounter: sent.editCounter, game: sent.game))
            controls[id]?.version = number
            give(id, to: pending.deviceID, claim: pending.id)
            return answer(200, handed + (try publicGame(id)) + "}")
        default:
            return answer(404, #"{"error":"not_found"}"#)
        }
    }

    private struct ClaimID: Decodable {
        let claimId: String
    }

    private func give(_ id: String, to device: String, claim: String) {
        controls[id]?.deviceID = device
        controls[id]?.scorerNumber += 1
        controls[id]?.editCounter = 0
        claims[id] = FakeClaim(id: claim, deviceID: device, askedAt: seconds, granted: true)
    }
}
