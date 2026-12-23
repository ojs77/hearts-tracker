import Foundation

/// Fetches the public list and keeps what the download rules permit.
struct GameDownloader {
    let api: SyncAPI
    let games: GameStore
    let players: PlayerStore
    let now: @Sendable () -> Date

    func run(_ limits: inout SyncLimits) async -> SyncChanges {
        var changes = SyncChanges()
        guard limits.mayDownload(at: now()), let reply = try? await api.download() else { return changes }
        switch reply {
        case .data(let data):
            // The players first, so that no game shows an unknown name. An unreadable player file
            // is left as it is.
            if (try? await players.merge(data.players)) != nil { changes.players = data.players }
            for remote in data.games {
                if (try? await games.apply(download: remote.game, version: remote.version)) == true {
                    changes.games.append(remote.game)
                }
            }
            for id in data.deletedGameIDs where (try? await games.hideDeleted(id)) == true {
                changes.removed.append(id)
            }
        case .limited(let seconds):
            limits.wait(seconds: seconds, allRequests: true, from: now())
        case .fault:
            break
        }
        return changes
    }
}
