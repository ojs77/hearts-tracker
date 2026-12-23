/// What this phone may do with a game. A copy of a game that another phone controls is view only
/// until this phone takes it over. A paused copy can also be resumed with no server.
public struct ScoringAccess: Equatable, Sendable {
    private let controlsGame: Bool
    private let status: GameStatus

    public init(controlsGame: Bool, status: GameStatus) {
        self.controlsGame = controlsGame
        self.status = status
    }

    public var canScore: Bool { controlsGame }
    public var canCorrect: Bool { controlsGame }
    public var canResume: Bool { controlsGame || status == .paused }
}
