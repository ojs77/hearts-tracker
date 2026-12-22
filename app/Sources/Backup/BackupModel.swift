import Foundation
import HeartsCore
import Observation

/// Prepares what the Backup screen shows and shares.
@MainActor @Observable
final class BackupModel {
    private(set) var gamesNotUploaded: Int?
    private(set) var unreadableFiles = 0
    private(set) var exportedPlayers = 0
    private(set) var gamesFile: URL?
    private(set) var logFile: URL?
    private(set) var problem: String?

    private let store = AppServices.gameStore
    private let playerStore = AppServices.playerStore
    private let log = AppServices.log
    private let shareFiles = ShareFiles()

    func load() async {
        await prepareGames()
        // After the games, so that the shared log holds what happened to them.
        await prepareLog()
    }

    private func prepareGames() async {
        do {
            let library = try await store.loadAll()
            gamesNotUploaded = library.unsent.count
            for file in library.unreadable {
                try? await log.record(.unreadableGameFile(file.problem))
            }
            let export = await GameExport(unsentFrom: library, playerStore: playerStore)
            unreadableFiles = export.unreadable.count
            exportedPlayers = export.players?.count ?? 0
            gamesFile = try shareFiles.write(export)
            problem = nil
            try? await log.record(
                .exportPrepared(games: export.games.count, unreadable: export.unreadable.count))
        } catch {
            gamesFile = nil
            problem = "The games cannot be exported. Send the log."
            try? await log.record(.failed(.export, ErrorCode(error)))
        }
    }

    private func prepareLog() async {
        let text = await log.text()
        logFile = try? shareFiles.write(log: text)
    }
}
