/// What this phone may do with a game. Until take-over exists, a copy of a game that another
/// phone controls can only be resumed while it is paused; the server keeps both sets of rounds.
public struct ScoringAccess: Equatable, Sendable {
    private let controlsGame: Bool
    private let status: GameStatus
    private let isSettled: Bool

    public init(controlsGame: Bool, status: GameStatus, isSettled: Bool = false) {
        self.controlsGame = controlsGame
        self.status = status
        self.isSettled = isSettled
    }

    public var canScore: Bool { controlsGame }
    /// A finished game that is on the server is corrected there.
    public var canCorrect: Bool { controlsGame && !isSettled }
    public var canResume: Bool { controlsGame || status == .paused }
}
