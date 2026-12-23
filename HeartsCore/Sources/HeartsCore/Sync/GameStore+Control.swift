import Foundation

/// The changes of who scores a game.
extension GameStore {
    /// - Returns: the file to send. From now on the phone scores nothing in it.
    func beginHandover(_ id: UUID, claim: String) throws -> GameFile {
        try change(id) { $0.handingOver = claim }
    }

    /// The server did not take the handover, so the phone goes on.
    func endHandover(_ id: UUID) throws {
        try change(id) { $0.handingOver = nil }
    }

    /// "Keep scoring here": this request is not answered again.
    func keepScoring(_ id: UUID) throws {
        try change(id) { file in
            file.keptClaim = file.handingOver ?? file.keptClaim
            file.handingOver = nil
        }
    }

    /// Another phone scores the game now. The copy here follows the server from then on.
    func releaseControl(_ id: UUID) throws {
        try change(id) { file in
            file.controlsGame = false
            file.handingOver = nil
            file.keptClaim = nil
        }
    }

    /// The server says that this phone has control, under a newer scorer number than the file has.
    /// - Returns: `false` when the server's game has rounds that the file lacks, which a send
    ///   under the new number would take from view.
    func adopt(_ numbers: ScorerNumbers, for id: UUID, holding server: Game) throws -> Bool {
        var file = try load(id)
        guard numbers.scorerNumber > file.scorerNumber,
            server.rounds.allSatisfy(file.game.rounds.contains)
        else { return false }
        file.controlsGame = true
        file.scorerNumber = numbers.scorerNumber
        // A new number, so that the server does not take this for a repeat.
        file.editCounter = max(file.editCounter, numbers.editCounter) + 1
        file.keptClaim = nil
        try write(file, to: fileURL(for: id))
        return true
    }

    /// The server gave this phone the game. Rounds that are not uploaded are never replaced.
    /// - Returns: `false` when the file has such rounds.
    func takeControl(_ game: Game, version: Int, scorerNumber: Int, editCounter: Int) throws -> Bool {
        let url = fileURL(for: game.id)
        var file = GameFile(downloaded: game, version: version)
        if FileManager.default.fileExists(atPath: url.path) {
            file = try read(url)
            guard !file.isWaitingForUpload else { return false }
        } else {
            try FileManager.default.createDirectory(
                at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        }
        file.game = game
        file.controlsGame = true
        file.scorerNumber = scorerNumber
        file.serverVersion = version
        // The next save must be higher than what the server has.
        file.editCounter = max(file.editCounter, editCounter)
        file.confirmedEdit = file.editCounter
        file.handingOver = nil
        file.keptClaim = nil
        file.deletedOnServer = nil
        try write(file, to: url)
        return true
    }

    @discardableResult
    private func change(_ id: UUID, _ apply: (inout GameFile) -> Void) throws -> GameFile {
        var file = try load(id)
        apply(&file)
        try write(file, to: fileURL(for: id))
        return file
    }
}
