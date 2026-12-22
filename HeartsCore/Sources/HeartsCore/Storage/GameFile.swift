/// The content of one game file: the game and the state of its upload.
public struct GameFile: Equatable, Sendable, Codable {
    public static let currentSchemaVersion = 1

    public let schemaVersion: Int
    public internal(set) var game: Game
    /// This phone controls the game.
    public let controlsGame: Bool
    public let scorerNumber: Int
    /// Increases on every save.
    public internal(set) var editCounter: Int
    /// The last edit that the server confirmed.
    public let confirmedEdit: Int

    public var isWaitingForUpload: Bool { editCounter > confirmedEdit }

    /// The file of a game that was started on this phone and has not been saved.
    init(newGame game: Game) {
        schemaVersion = Self.currentSchemaVersion
        self.game = game
        controlsGame = true
        scorerNumber = 0
        editCounter = 0
        confirmedEdit = 0
    }
}
