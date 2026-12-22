import Foundation

/// The life of the session on this phone: open it, check it, and remove it.
public struct AccountSession: Sendable {
    private let api: AccountAPI
    private let tokens: any SessionTokenStore

    public init(baseURL: URL, transport: any APITransport, tokens: any SessionTokenStore) {
        api = AccountAPI(baseURL: baseURL, transport: transport)
        self.tokens = tokens
    }

    public var isSignedIn: Bool {
        (try? tokens.load()) != nil
    }

    public func signIn(idToken: String) async throws -> Account {
        let token = try await api.openSession(idToken: idToken)
        try tokens.save(token)
        return try await confirm(token)
    }

    /// - Returns: `nil` when the phone holds no session.
    public func currentAccount() async throws -> Account? {
        guard let token = try tokens.load() else { return nil }
        return try await confirm(token)
    }

    /// Removes the session from the phone only. The server keeps it until it expires.
    public func signOut() throws {
        try tokens.delete()
    }

    private func confirm(_ token: String) async throws -> Account {
        do {
            return try await api.account(sessionToken: token)
        } catch AccountError.sessionEnded {
            try tokens.delete()
            throw AccountError.sessionEnded
        }
    }
}
