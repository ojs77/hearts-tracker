/// What this phone may do with a game. A copy of a game that another phone controls is view only
/// until this phone takes it over. A paused copy can also be resumed with no server.
public struct ScoringAccess: Equatable, Sendable {
    private let controlsGame: Bool
    private let status: GameStatus
    private let isSettled: Bool

    public init(controlsGame: Bool, status: GameStatus, isSettled: Bool = false) {
        self.controlsGame = controlsGame
        self.status = status
        self.isSettled = isSettled
    }

    /// A resume, which also works with no server, is the one change that takes over a copy.
    public static func takesOver(from old: GameStatus, to new: GameStatus) -> Bool {
        old == .paused && new == .active
    }

    public var canScore: Bool { controlsGame }
    /// A finished game that is on the server is corrected there.
    public var canCorrect: Bool { controlsGame && !isSettled }
    public var canResume: Bool { controlsGame || status == .paused }
}
