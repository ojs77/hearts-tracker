/// The content of one game file: the game and the state of its upload.
public struct GameFile: Equatable, Sendable, Codable {
    public static let currentSchemaVersion = 1

    public let schemaVersion: Int
    public internal(set) var game: Game
    /// This phone controls the game. A download never changes such a game.
    public internal(set) var controlsGame: Bool
    public internal(set) var scorerNumber: Int
    /// Increases on every save.
    public internal(set) var editCounter: Int
    /// The last edit that the server confirmed.
    public internal(set) var confirmedEdit: Int
    /// The newest server version whose game this file held. Optional, so that older files still load.
    public internal(set) var serverVersion: Int?
    /// The edit that the server refused. It is not sent again until the game changes.
    public internal(set) var refusedEdit: Int?
    /// The game is deleted on the server. The file is kept, so that a restore can bring it back.
    public internal(set) var deletedOnServer: Bool?

    /// The request that this phone is handing the game to. It scores nothing until that is over.
    public internal(set) var handingOver: String?
    /// The request that the scorer refused with "Keep scoring here".
    public internal(set) var keptClaim: String?
    /// The server kept an upload of this game apart, and the person has not read that yet.
    public internal(set) var keptAside: Bool?

    public var scoresHere: Bool { controlsGame && handingOver == nil }

    public var isHandingOver: Bool { handingOver != nil }

    public var isDeleted: Bool { deletedOnServer == true }

    public var isKeptAside: Bool { keptAside == true }

    /// The game is over and on the server, so it is changed there and no longer on this phone only.
    /// A game that still needs the choice between reopen and count is not settled.
    public var isSettled: Bool { game.status.isOver && !isWaitingForUpload && !game.needsEndDecision }

    public var isWaitingForUpload: Bool { editCounter > confirmedEdit }

    public var isRefused: Bool { isWaitingForUpload && refusedEdit == editCounter }

    /// The file of a game that was started on this phone and has not been saved.
    init(newGame game: Game) {
        schemaVersion = Self.currentSchemaVersion
        self.game = game
        controlsGame = true
        scorerNumber = 0
        editCounter = 0
        confirmedEdit = 0
    }

    /// The copy of a game that another phone controls. The scorer number is never public.
    init(downloaded game: Game, version: Int) {
        self.init(newGame: game)
        controlsGame = false
        serverVersion = version
    }
}
