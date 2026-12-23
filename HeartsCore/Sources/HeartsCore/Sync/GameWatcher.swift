import Foundation

/// Brings one game from the server to the phone, as the download rules permit. It needs no account.
struct GameWatcher: Sendable {
    let api: LiveAPI
    let games: GameStore
    let players: PlayerStore

    struct Sight {
        var isLive = false
        /// The server's game, when it answered.
        var current: Game?
        var changes = SyncChanges()
    }

    func look(at id: UUID) async -> Sight {
        var sight = Sight()
        guard let remote = try? await api.game(id),
            remote.game.schemaVersion == GameFile.currentSchemaVersion
        else { return sight }
        sight.isLive = true
        sight.current = remote.game.game
        // The players first, so that the game shows no unknown name.
        if (try? await players.merge(remote.players)) != nil { sight.changes.players = remote.players }
        if (try? await games.apply(download: remote.game.game, version: remote.game.version)) == true {
            sight.changes.games = [remote.game.game]
        }
        return sight
    }
}
