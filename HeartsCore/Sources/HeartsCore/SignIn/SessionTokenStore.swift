/// Keeps the session token of the server on the phone.
public protocol SessionTokenStore: Sendable {
    func load() throws -> String?
    func save(_ token: String) throws
    func delete() throws
}
