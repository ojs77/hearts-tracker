/// What this phone may do with a game. Until take-over exists, a copy of a game that another
/// phone controls can only be resumed while it is paused; the server keeps both sets of rounds.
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
