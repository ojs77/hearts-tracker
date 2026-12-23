import Foundation

/// All the game files on the phone, as far as this app can read them.
public struct GameLibrary: Equatable, Sendable {
    public let files: [GameFile]
    public let unreadable: [UnreadableGameFile]
}

extension GameLibrary {
    /// The games to show: all but those that are deleted on the server.
    public var visible: [GameFile] { files.filter { !$0.isDeleted } }
}

public struct UnreadableGameFile: Equatable, Sendable {
    public let url: URL
    public let problem: GameFileProblem
}

/// The only writer of game files. An app must have one store for its game directory.
/// The store deletes no game file and saves over no file that it cannot read.
public actor GameStore {
    private static let fileExtension = "json"

    private let directory: URL
    private let writer: AtomicFileWriter
    private let coder = GameFileCoder()

    public init(directory: URL, writer: AtomicFileWriter = AtomicFileWriter()) {
        self.directory = directory
        self.writer = writer
    }

    public nonisolated func fileURL(for id: UUID) -> URL {
        directory.appendingPathComponent(id.uuidString.lowercased())
            .appendingPathExtension(Self.fileExtension)
    }

    /// Saves the game and increases its edit counter. The upload state in the file is kept.
    /// A phone that resumes a paused copy controls it from then on. Any other change of a copy,
    /// as from an editor that was still open, is uploaded and kept by the server but takes nothing.
    @discardableResult
    public func save(_ game: Game) throws -> GameFile {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let url = fileURL(for: game.id)
        var file =
            FileManager.default.fileExists(atPath: url.path)
            ? try read(url) : GameFile(newGame: game)
        if ScoringAccess.takesOver(from: file.game.status, to: game.status) { file.controlsGame = true }
        file.game = game
        file.editCounter += 1
        try write(file, to: url)
        return file
    }

    /// Keeps a game from the server. It changes no game with unsent edits, applies no older version
    /// and replaces no file that it cannot read. A game that this phone controls changes only when
    /// it is over: then a higher version is a correction, and the phone gives up control.
    /// - Returns: `true` when the file changed.
    @discardableResult
    public func apply(download game: Game, version: Int) throws -> Bool {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let url = fileURL(for: game.id)
        var file = GameFile(downloaded: game, version: version)
        if FileManager.default.fileExists(atPath: url.path) {
            guard var old = try? read(url), !old.isWaitingForUpload,
                old.isDeleted
                    || version > old.serverVersion ?? 0 && (!old.controlsGame || old.game.status.isOver)
            else { return false }
            old.controlsGame = false
            old.deletedOnServer = nil
            old.game = game
            old.serverVersion = version
            file = old
        }
        try write(file, to: url)
        return true
    }

    /// Keeps the game that the server answered to a change that the person asked for. Unlike a
    /// download, it also replaces a game that this phone plays. A game with unsent edits stays.
    /// - Parameter control: Set when this phone controls the game from now on.
    func apply(
        change game: Game, version: Int, control: (scorerNumber: Int, editCounter: Int)?
    ) throws {
        let url = fileURL(for: game.id)
        var file = GameFile(downloaded: game, version: version)
        if FileManager.default.fileExists(atPath: url.path) {
            file = try read(url)
            guard !file.isWaitingForUpload else { return }
        }
        file.game = game
        file.serverVersion = version
        file.controlsGame = control != nil
        file.deletedOnServer = nil
        // The server gave out control anew, so an earlier handover or refusal of one is over.
        file.handingOver = nil
        file.keptClaim = nil
        if let control {
            file.scorerNumber = control.scorerNumber
            // The next save is then higher than the counter of the server.
            file.editCounter = max(file.editCounter, control.editCounter)
            file.confirmedEdit = file.editCounter
        }
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try write(file, to: url)
    }

    /// The person has read that the server kept an upload apart.
    public func dismissKeptAside(_ id: UUID) throws {
        var file = try load(id)
        file.keptAside = nil
        try write(file, to: fileURL(for: id))
    }

    /// Hides a game that is deleted on the server. A game with unsent edits stays.
    /// - Returns: `true` when the game was hidden now.
    func hideDeleted(_ id: UUID) throws -> Bool {
        guard FileManager.default.fileExists(atPath: fileURL(for: id).path) else { return false }
        var file = try load(id)
        guard !file.isWaitingForUpload, !file.isDeleted else { return false }
        file.deletedOnServer = true
        file.controlsGame = false
        try write(file, to: fileURL(for: id))
        return true
    }

    /// The server has this edit. A later edit still waits.
    /// - Parameter version: The server version that holds the same game, if the current one does.
    func markConfirmed(_ id: UUID, edit: Int, version: Int?, keptAside: Bool) throws {
        var file = try load(id)
        if keptAside {
            file.keptAside = true
            // The file holds something that no current version holds, so the current one is news.
            file.serverVersion = nil
        }
        file.confirmedEdit = max(file.confirmedEdit, min(edit, file.editCounter))
        if let version { file.serverVersion = max(version, file.serverVersion ?? 0) }
        try write(file, to: fileURL(for: id))
    }

    /// The server can never save this edit.
    func markRefused(_ id: UUID, edit: Int) throws {
        var file = try load(id)
        file.refusedEdit = edit
        try write(file, to: fileURL(for: id))
    }

    func write(_ file: GameFile, to url: URL) throws {
        try writer.write(coder.encode(file), to: url)
    }

    public func load(_ id: UUID) throws -> GameFile {
        try read(fileURL(for: id))
    }

    /// Newest games first. An unreadable file does not stop the others from loading.
    public func loadAll() throws -> GameLibrary {
        guard FileManager.default.fileExists(atPath: directory.path) else {
            return GameLibrary(files: [], unreadable: [])
        }
        var files: [GameFile] = []
        var unreadable: [UnreadableGameFile] = []
        let urls = try FileManager.default.contentsOfDirectory(
            at: directory, includingPropertiesForKeys: nil)
        for url in urls where url.pathExtension == Self.fileExtension {
            do {
                files.append(try read(url))
            } catch {
                unreadable.append(UnreadableGameFile(url: url, problem: error))
            }
        }
        return GameLibrary(
            files: files.sorted { $0.game.startedAt > $1.game.startedAt },
            unreadable: unreadable.sorted { $0.url.lastPathComponent < $1.url.lastPathComponent })
    }

    func read(_ url: URL) throws(GameFileProblem) -> GameFile {
        guard let data = try? Data(contentsOf: url) else { throw .damaged }
        let file = try coder.decode(data)
        // A copy under another name would show one game twice and would never be saved to.
        guard url.lastPathComponent == fileURL(for: file.game.id).lastPathComponent else {
            throw .damaged
        }
        return file
    }
}
