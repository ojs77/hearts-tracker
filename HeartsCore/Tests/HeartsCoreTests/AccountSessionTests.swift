import Foundation
import HeartsCore
import XCTest

/// Answers as the Worker does, and keeps what the phone asked.
private actor FakeAPI: APITransport {
    private var replies: [Result<APIResponse, URLError>]
    private(set) var requests: [APIRequest] = []

    init(_ replies: [Result<APIResponse, URLError>]) {
        self.replies = replies
    }

    func send(_ request: APIRequest) async throws -> APIResponse {
        requests.append(request)
        return try replies.removeFirst().get()
    }
}

private final class MemoryTokens: SessionTokenStore, @unchecked Sendable {
    var token: String?

    init(_ token: String? = nil) {
        self.token = token
    }

    func load() throws -> String? { token }
    func save(_ token: String) throws { self.token = token }
    func delete() throws { token = nil }
}

private func reply(_ status: Int, _ json: String) -> Result<APIResponse, URLError> {
    .success(APIResponse(status: status, body: Data(json.utf8)))
}

private let account = #"{"id":"a1","provider":"google","displayName":"Player A"}"#
private let opened = reply(201, #"{"sessionToken":"session-1","account":\#(account)}"#)
private let found = reply(200, #"{"account":\#(account)}"#)
private let refused = reply(401, #"{"error":"unauthorized"}"#)
private let offline = Result<APIResponse, URLError>.failure(URLError(.notConnectedToInternet))

final class AccountSessionTests: XCTestCase {
    private let base = URL(string: "https://api.example.com")!

    private func session(_ api: FakeAPI, _ tokens: MemoryTokens) -> AccountSession {
        AccountSession(baseURL: base, transport: api, tokens: tokens)
    }

    private func assertFails<T>(
        _ expected: AccountError, _ work: () async throws -> T,
        file: StaticString = #filePath, line: UInt = #line
    ) async {
        do {
            _ = try await work()
            XCTFail("no error", file: file, line: line)
        } catch {
            XCTAssertEqual(error as? AccountError, expected, file: file, line: line)
        }
    }

    func testSignInKeepsTheSessionTokenAndConfirmsItWithTheServer() async throws {
        let api = FakeAPI([opened, found])
        let tokens = MemoryTokens()

        let signedIn = try await session(api, tokens).signIn(idToken: "google-id-token")

        XCTAssertEqual(signedIn, Account(id: "a1", provider: "google", displayName: "Player A"))
        XCTAssertEqual(tokens.token, "session-1")
        let requests = await api.requests
        XCTAssertEqual(requests.map(\.method), ["POST", "GET"])
        XCTAssertEqual(
            requests.map(\.url.absoluteString),
            ["https://api.example.com/v1/session", "https://api.example.com/v1/account"])
        let body = try XCTUnwrap(requests[0].body)
        XCTAssertEqual(
            try JSONDecoder().decode([String: String].self, from: body), ["idToken": "google-id-token"])
        XCTAssertEqual(requests[1].headers["Authorization"], "Bearer session-1")
    }

    func testARefusedSignInKeepsNothing() async {
        let tokens = MemoryTokens()

        await assertFails(.refused) {
            try await self.session(FakeAPI([refused]), tokens).signIn(idToken: "google-id-token")
        }

        XCTAssertNil(tokens.token)
    }

    func testAServerFaultAndALostConnectionAreToldApart() async {
        await assertFails(.server(status: 500)) {
            try await self.session(FakeAPI([reply(500, "")]), MemoryTokens()).signIn(idToken: "t")
        }
        await assertFails(.unreachable) {
            try await self.session(FakeAPI([offline]), MemoryTokens()).signIn(idToken: "t")
        }
        await assertFails(.unexpectedReply) {
            try await self.session(FakeAPI([reply(201, "<html>")]), MemoryTokens()).signIn(idToken: "t")
        }
    }

    func testWithoutASessionTheServerIsNotAsked() async throws {
        let api = FakeAPI([])

        let current = try await session(api, MemoryTokens()).currentAccount()

        XCTAssertNil(current)
        let requests = await api.requests
        XCTAssertTrue(requests.isEmpty)
    }

    func testAnEndedSessionIsRemovedButALostConnectionKeepsIt() async {
        let tokens = MemoryTokens("session-1")

        await assertFails(.unreachable) {
            try await self.session(FakeAPI([offline]), tokens).currentAccount()
        }
        XCTAssertEqual(tokens.token, "session-1")

        await assertFails(.sessionEnded) {
            try await self.session(FakeAPI([refused]), tokens).currentAccount()
        }
        XCTAssertNil(tokens.token)
    }

    func testSignOutRemovesTheSessionFromThePhone() async throws {
        let api = FakeAPI([])
        let tokens = MemoryTokens("session-1")

        try session(api, tokens).signOut()

        XCTAssertNil(tokens.token)
        let requests = await api.requests
        XCTAssertTrue(requests.isEmpty)
    }
}
