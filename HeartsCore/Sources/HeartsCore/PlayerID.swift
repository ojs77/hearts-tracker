/// Identifies a player. A game stores IDs only, never names.
public struct PlayerID: Hashable, Sendable, Codable, RawRepresentable, CodingKeyRepresentable {
    public let rawValue: String

    public init(rawValue: String) {
        self.rawValue = rawValue
    }

    public init(_ rawValue: String) {
        self.rawValue = rawValue
    }
}
