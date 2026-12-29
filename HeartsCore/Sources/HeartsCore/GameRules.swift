/// The settings that are chosen when a game starts.
public struct GameRules: Equatable, Sendable, Codable {
    public static let defaultTarget = 100
    public static let allowedTargets = 1...1000
    public static let allowedPlayers = 4...6
    /// A limit against damaged or hostile data, far above a real game.
    public static let maximumRounds = 500

    /// The game ends after the round in which a player reaches this total.
    public let target: Int

    public init(target: Int = GameRules.defaultTarget) {
        self.target = target
    }
}
