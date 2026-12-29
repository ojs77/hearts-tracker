/// Why a change to a game was refused.
public enum GameError: Error, Equatable, Sendable {
    /// A game has 4 to 6 different players.
    case playerCount
    case invalidTarget
    /// The hearts or the Queen holder of a round cannot happen with these players.
    case invalidRound
    case duplicateRound
    case unknownRound
    case tooManyRounds
    case playersFixed
    /// The status of the game does not permit this change.
    case notAllowedNow
}
