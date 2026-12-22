/// The settings that are chosen when a game starts.
public struct GameRules: Equatable, Sendable {
    public static let defaultTarget = 100

    /// The game ends after the round in which a player reaches this total.
    public let target: Int

    public init(target: Int = GameRules.defaultTarget) {
        self.target = target
    }
}
