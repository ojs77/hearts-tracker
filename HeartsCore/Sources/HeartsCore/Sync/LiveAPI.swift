import Foundation

/// The requests and replies of the live view and of take-over. Every call throws only when no
/// reply arrives.
struct LiveAPI: Sendable {
    let baseURL: URL
    let transport: any APITransport

    /// One game as anyone sees it.
    struct PublicGame: Decodable {
        let game: RemoteGame
        let players: [Player]
    }

    struct Control: Decodable {
        struct Scorer: Decodable {
            let playerId: String?
        }

        struct Claim: Decodable {
            let id: String
            let yours: Bool
        }

        let controls: Bool
        let status: String
        let scorer: Scorer
        let claim: Claim?
    }

    enum ClaimReply {
        case granted(RemoteGame, scorerNumber: Int, editCounter: Int)
        case waiting
        case refused(LiveProblem)
    }

    enum HandoverReply {
        /// - keptAside: the server holds part of this upload as a side version.
        case handedOver(RemoteGame?, keptAside: Bool)
        /// The server has the upload, but control did not pass in this request.
        case saved(RemoteGame?, keptAside: Bool, lostControl: Bool)
        case noClaim
        /// This request can never go through as it is.
        case rejected
        case unauthorized
        case fault
    }

    private struct Reply: Decodable {
        struct Numbers: Decodable {
            let scorerNumber: Int
            let editCounter: Int
        }

        let result: String?
        let error: String?
        let control: Numbers?
        let keptAside: Bool?
        let controls: Bool?
    }

    private struct Current: Decodable {
        let game: RemoteGame
    }

    private struct Handover: Encodable {
        let upload: GameUpload
        let claimId: String

        private enum CodingKeys: String, CodingKey {
            case claimId
        }

        func encode(to encoder: any Encoder) throws {
            try upload.encode(to: encoder)
            var values = encoder.container(keyedBy: CodingKeys.self)
            try values.encode(claimId, forKey: .claimId)
        }
    }

    func game(_ id: UUID) async throws -> PublicGame? {
        let response = try await transport.send(APIRequest(method: "GET", url: url(id)))
        guard response.status == 200 else { return nil }
        return decode(PublicGame.self, response)
    }

    func control(_ id: UUID, device: String, token: String) async throws -> Control? {
        let response = try await send("GET", url(id, "control", device: device), token: token)
        guard response.status == 200 else { return nil }
        return decode(Control.self, response)
    }

    func claim(_ id: UUID, device: String, token: String) async throws -> ClaimReply {
        let body = try? JSONEncoder().encode(["deviceId": device])
        let response = try await send("POST", url(id, "claim"), token: token, body: body)
        let reply = decode(Reply.self, response)
        switch (response.status, reply?.error) {
        case (200, _):
            if reply?.result == "waiting" { return .waiting }
            guard reply?.result == "granted", let numbers = reply?.control,
                let current = decode(Current.self, response)
            else { return .refused(.serverFault) }
            return .granted(
                current.game, scorerNumber: numbers.scorerNumber, editCounter: numbers.editCounter)
        case (401, _): return .refused(.signedOut)
        case (403, _): return .refused(.blocked)
        case (404, _): return .refused(.notOnServer)
        case (409, "claim_pending"): return .refused(.anotherPhoneAsked)
        case (409, _): return .refused(.gameOver)
        case (429, _): return .refused(.limited)
        default: return .refused(.serverFault)
        }
    }

    func cancel(_ id: UUID, device: String, token: String) async throws {
        _ = try await send("DELETE", url(id, "claim", device: device), token: token)
    }

    func handOver(_ upload: GameUpload, claim: String, token: String) async throws -> HandoverReply {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        guard let body = try? encoder.encode(Handover(upload: upload, claimId: claim)) else { return .fault }
        let response = try await send("POST", url(upload.game.id, "handover"), token: token, body: body)
        let reply = decode(Reply.self, response)
        let current = decode(Current.self, response)?.game
        switch (response.status, reply?.result) {
        case (200, "handedOver"): return .handedOver(current, keptAside: reply?.keptAside == true)
        case (200, "accepted"), (200, "unchanged"):
            return .saved(current, keptAside: false, lostControl: false)
        case (200, "sideVersion"):
            return .saved(current, keptAside: true, lostControl: reply?.controls != true)
        case (401, _): return .unauthorized
        case (409, _) where reply?.error == "no_claim": return .noClaim
        case (403, _), (409, _), (413, _), (422, _), (429, _): return .rejected
        default: return .fault
        }
    }

    private func url(_ id: UUID, _ part: String? = nil, device: String? = nil) -> URL {
        var url = baseURL.appending(path: "v1/games/\(id.uuidString.lowercased())")
        if let part { url.append(path: part) }
        if let device { url.append(queryItems: [URLQueryItem(name: "deviceId", value: device)]) }
        return url
    }

    private func send(_ method: String, _ url: URL, token: String, body: Data? = nil) async throws -> APIResponse {
        var headers = ["Authorization": "Bearer \(token)"]
        if body != nil { headers["Content-Type"] = "application/json" }
        return try await transport.send(APIRequest(method: method, url: url, headers: headers, body: body))
    }

    private func decode<Value: Decodable>(_ type: Value.Type, _ response: APIResponse) -> Value? {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try? decoder.decode(type, from: response.body)
    }
}
