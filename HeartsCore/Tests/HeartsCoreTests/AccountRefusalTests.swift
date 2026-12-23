import Foundation
import HeartsCore
import XCTest

private struct Refusing: APITransport {
    let status: Int
    let error: String

    func send(_ request: APIRequest) async throws -> APIResponse {
        APIResponse(status: status, body: Data(#"{"error":"\#(error)"}"#.utf8))
    }
}

final class AccountRefusalTests: XCTestCase {
    private func failure(_ status: Int, _ error: String, tokens: PhoneTokens) async -> AccountError? {
        let session = AccountSession(
            baseURL: URL(string: "https://api.example.com")!,
            transport: Refusing(status: status, error: error), tokens: tokens)
        do {
            _ = try await session.currentAccount()
            return nil
        } catch {
            return error as? AccountError
        }
    }

    func testABlockAndALimitAreNotShownAsServerFaultsAndKeepTheSession() async {
        let tokens = PhoneTokens("session-1")

        let blocked = await failure(403, "blocked", tokens: tokens)
        let limited = await failure(429, "write_limit", tokens: tokens)

        XCTAssertEqual(blocked, .blocked)
        XCTAssertEqual(limited, .limited)
        XCTAssertEqual(tokens.token, "session-1")
    }
}
