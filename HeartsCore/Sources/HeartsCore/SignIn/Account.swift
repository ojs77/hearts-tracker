/// What the server says about the signed-in person.
public struct Account: Codable, Equatable, Sendable {
    public let id: String
    public let provider: String
    public let displayName: String?
    /// The player that this account is linked to ("This is me").
    public let playerId: PlayerID?

    public init(id: String, provider: String, displayName: String?, playerId: PlayerID? = nil) {
        self.id = id
        self.provider = provider
        self.displayName = displayName
        self.playerId = playerId
    }
}
