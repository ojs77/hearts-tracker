import Foundation

/// All the game files on the phone, as far as this app can read them.
public struct GameLibrary: Equatable, Sendable {
    public let files: [GameFile]
    public let unreadable: [UnreadableGameFile]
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
    @discardableResult
    public func save(_ game: Game) throws -> GameFile {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let url = fileURL(for: game.id)
        var file =
            FileManager.default.fileExists(atPath: url.path)
            ? try read(url) : GameFile(newGame: game)
        file.game = game
        file.editCounter += 1
        try writer.write(coder.encode(file), to: url)
        return file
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

    private func read(_ url: URL) throws(GameFileProblem) -> GameFile {
        guard let data = try? Data(contentsOf: url) else { throw .damaged }
        let file = try coder.decode(data)
        // A copy under another name would show one game twice and would never be saved to.
        guard url.lastPathComponent == fileURL(for: file.game.id).lastPathComponent else {
            throw .damaged
        }
        return file
    }
}
