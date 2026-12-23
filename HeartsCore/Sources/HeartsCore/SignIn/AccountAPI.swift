import Foundation

/// The requests and replies of the server's account routes.
struct AccountAPI: Sendable {
    let baseURL: URL
    let transport: any APITransport

    func openSession(idToken: String) async throws -> String {
        let request = APIRequest(
            method: "POST", url: baseURL.appending(path: "v1/session"),
            headers: ["Content-Type": "application/json"],
            body: try JSONEncoder().encode(["idToken": idToken]))
        let reply: SessionReply = try await send(request, expecting: 201, refusal: .refused)
        return reply.sessionToken
    }

    func account(sessionToken: String) async throws -> Account {
        let request = APIRequest(
            method: "GET", url: baseURL.appending(path: "v1/account"),
            headers: ["Authorization": "Bearer \(sessionToken)"])
        let reply: AccountReply = try await send(request, expecting: 200, refusal: .sessionEnded)
        return reply.account
    }

    func link(_ player: PlayerID, sessionToken: String) async throws -> Account {
        try await linkRequest("PUT", body: try JSONEncoder().encode(["playerId": player.rawValue]), sessionToken)
    }

    func unlink(sessionToken: String) async throws -> Account {
        try await linkRequest("DELETE", body: nil, sessionToken)
    }

    private func linkRequest(_ method: String, body: Data?, _ sessionToken: String) async throws -> Account {
        let request = APIRequest(
            method: method, url: baseURL.appending(path: "v1/account/player"),
            headers: ["Authorization": "Bearer \(sessionToken)", "Content-Type": "application/json"],
            body: body)
        let reply: AccountReply = try await send(request, expecting: 200, refusal: .sessionEnded)
        return reply.account
    }

    private func send<Reply: Decodable>(
        _ request: APIRequest, expecting status: Int, refusal: AccountError
    ) async throws -> Reply {
        let response: APIResponse
        do {
            response = try await transport.send(request)
        } catch {
            throw AccountError.unreachable
        }
        if response.status == 401 { throw refusal }
        if response.status == 403 { throw AccountError.blocked }
        if response.status == 429 { throw AccountError.limited }
        if response.status == 409 { throw AccountError.playerTaken }
        if response.status == 404 { throw AccountError.unknownPlayer }
        guard response.status == status else { throw AccountError.server(status: response.status) }
        do {
            return try JSONDecoder().decode(Reply.self, from: response.body)
        } catch {
            throw AccountError.unexpectedReply
        }
    }

    private struct SessionReply: Decodable {
        let sessionToken: String
    }

    private struct AccountReply: Decodable {
        let account: Account
    }
}
