import Foundation
import HeartsCore
import Observation

/// A file that the app cannot use. The app keeps it and shows it.
struct FileProblem: Identifiable, Equatable {
    let name: String
    let reason: String

    var id: String { name }

    init(url: URL, problem: GameFileProblem) {
        name = url.lastPathComponent
        switch problem {
        case .damaged: reason = "The file is damaged."
        case .newerSchema: reason = "A newer version of the app wrote this file."
        }
    }
}

/// The games and players that the screens show. A change shows at once and is then saved.
@MainActor
@Observable
final class Scorebook {
    private(set) var isLoaded = false
    /// Newest first.
    private(set) var games: [Game] = [] {
        didSet { revision += 1 }
    }
    /// Increases with every change of the games.
    private(set) var revision = 0
    private(set) var roster = PlayerRoster()
    private(set) var fileProblems: [FileProblem] = []
    /// False while the player file cannot be read. It must not be replaced.
    private(set) var canChangePlayers = true
    /// The last change that did not work.
    var failure: String?
    /// Runs when a game is in its file.
    var onGameSaved: (() -> Void)?

    /// The games that this phone controls. The others are copies from the server.
    private var controlled: Set<Game.ID> = []
    /// Games that are over and on the server, so they are changed there.
    private var settled: Set<Game.ID> = []
    /// Games that this phone is handing to another phone.
    private(set) var handingOver: Set<Game.ID> = []
    /// Games with rounds that the server keeps apart, until the person has read that.
    private var keptAside: Set<Game.ID> = []

    private let folder: DataFolder
    private let gameStore: GameStore
    private let playerStore: PlayerStore
    private var lastWrite: Task<Void, Never>?

    /// The stores of `DataFolder` are shared with the Backup screen.
    init(folder: DataFolder, gameStore: GameStore, playerStore: PlayerStore) {
        self.folder = folder
        self.gameStore = gameStore
        self.playerStore = playerStore
    }

    func load() async {
        guard !isLoaded else { return }
        #if DEBUG
            await SampleData.writeIfRequested(to: folder)
        #endif
        var problems: [FileProblem] = []
        do {
            roster = try await playerStore.load()
        } catch {
            canChangePlayers = false
            problems.append(FileProblem(url: folder.players, problem: error))
        }
        do {
            let library = try await gameStore.loadAll()
            controlled = Set(library.visible.filter(\.scoresHere).map(\.game.id))
            handingOver = Set(library.visible.filter(\.isHandingOver).map(\.game.id))
            games = library.visible.map(\.game)
            settled = Set(library.visible.filter(\.isSettled).map(\.game.id))
            keptAside = Set(library.visible.filter(\.isKeptAside).map(\.game.id))
            problems += library.unreadable.map { FileProblem(url: $0.url, problem: $0.problem) }
        } catch {
            failure = "The saved games cannot be listed. \(error.localizedDescription)"
        }
        fileProblems = problems
        isLoaded = true
    }

    func game(_ id: Game.ID) -> Game? {
        games.first { $0.id == id }
    }

    func access(to game: Game) -> ScoringAccess {
        ScoringAccess(
            controlsGame: controlled.contains(game.id), status: game.status, isSettled: isSettled(game.id))
    }

    /// Shows what a sync brought. The store has decided what changed, so the files are read again.
    func apply(_ changes: SyncChanges) async {
        var merged = roster
        let added = merged.merge(changes.players)
        if changes.merges.map({ merged.setMerges($0) }) == true || added { save(merged) }
        for id in Set(changes.games.map(\.id) + changes.removed + changes.confirmed) {
            await refresh(id)
        }
    }

    // MARK: Shared history

    func isSettled(_ id: Game.ID) -> Bool { settled.contains(id) }

    func isKeptAside(_ id: Game.ID) -> Bool { keptAside.contains(id) }

    func dismissKeptAside(_ id: Game.ID) {
        keptAside.remove(id)
        write { [gameStore] in try await gameStore.dismissKeptAside(id) }
    }

    /// Shows the file of a game that a request to the server changed.
    func adopt(_ id: Game.ID) async {
        await refresh(id)
        if game(id)?.status == .active && controlled.contains(id) { pauseGames(except: id) }
    }

    func add(_ merge: PlayerMerge) {
        var changed = roster
        changed.add(merge)
        save(changed)
    }

    func remove(_ merge: PlayerMerge) {
        var changed = roster
        changed.remove(merge)
        save(changed)
    }

    /// Reads one game and its control again from its file.
    func refresh(_ id: Game.ID) async {
        var before: Int
        var file: GameFile?
        // A change on the screen during the read is newer than the file. Then read again.
        repeat {
            await lastWrite?.value
            before = revision
            file = try? await gameStore.load(id)
        } while before != revision
        guard let file else { return }
        var updated = games.filter { $0.id != id }
        if !file.isDeleted { updated.append(file.game) }
        updated.sort { $0.startedAt > $1.startedAt }
        if file.scoresHere && !file.isDeleted {
            controlled.insert(id)
        } else {
            controlled.remove(id)
        }
        if file.isHandingOver && !file.isDeleted { handingOver.insert(id) } else { handingOver.remove(id) }
        if file.isSettled && !file.isDeleted { settled.insert(id) } else { settled.remove(id) }
        if file.isKeptAside && !file.isDeleted { keptAside.insert(id) } else { keptAside.remove(id) }
        if updated != games { games = updated }
    }

    func name(of id: PlayerID) -> String {
        roster.name(of: id) ?? "Unknown player"
    }

    func names(of game: Game) -> String {
        game.players.map { name(of: $0) }.joined(separator: ", ")
    }

    func summary(of game: Game) -> GameSummary {
        GameSummary(game: game) { [roster] in roster.name(of: $0) ?? "Unknown player" }
    }

    // MARK: Players

    @discardableResult
    func addPlayer(_ name: String) throws -> Player {
        var changed = roster
        let player = try changed.add(name: name)
        save(changed)
        return player
    }

    func removePlayer(_ id: PlayerID) {
        var changed = roster
        changed.retire(id)
        save(changed)
    }

    // MARK: Games

    /// Another game that is still active is paused.
    func startGame(players: [PlayerID], target: Int) -> Game.ID? {
        do {
            let game = try Game(players: players, rules: GameRules(target: target))
            controlled.insert(game.id)
            games.insert(game, at: 0)
            save(game)
            pauseGames(except: game.id)
            return game.id
        } catch {
            failure = "The game cannot start. The target must be from 1 to 1000."
            return nil
        }
    }

    @discardableResult
    func change(_ id: Game.ID, _ apply: (inout Game) throws -> Void) -> Bool {
        guard let index = games.firstIndex(where: { $0.id == id }) else { return false }
        var game = games[index]
        do {
            try apply(&game)
        } catch {
            failure = "This change is not possible now."
            return false
        }
        // A resume takes over a copy, as `GameStore.save` records.
        if ScoringAccess.takesOver(from: games[index].status, to: game.status) { controlled.insert(id) }
        settled.remove(id)
        games[index] = game
        save(game)
        if game.status == .active && controlled.contains(id) { pauseGames(except: id) }
        return true
    }

    private func pauseGames(except id: Game.ID) {
        // A game that another phone is scoring stays as it is.
        for other in games where other.id != id && other.status == .active && controlled.contains(other.id) {
            change(other.id) { try $0.pause() }
        }
    }

    // MARK: Saving

    private func save(_ game: Game) {
        write({ [gameStore] in try await gameStore.save(game) }, then: { [weak self] in self?.onGameSaved?() })
    }

    private func save(_ changed: PlayerRoster) {
        guard canChangePlayers else { return }
        roster = changed
        write { [playerStore] in try await playerStore.save(changed) }
    }

    /// Writes run one after the other, so an older state never replaces a newer one.
    private func write(
        _ operation: @escaping @Sendable () async throws -> Void,
        then done: @escaping @MainActor () -> Void = {}
    ) {
        let previous = lastWrite
        lastWrite = Task {
            await previous?.value
            do {
                try await operation()
                done()
            } catch {
                failure = "The last change is not saved. \(error.localizedDescription)"
            }
        }
    }
}
