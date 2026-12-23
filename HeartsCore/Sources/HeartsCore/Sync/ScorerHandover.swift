import Foundation

/// The scoring phone's side of a take-over: it sends everything and gives up the game in one step.
/// Until the server answers, the file says "handing over", also after a restart.
struct ScorerHandover: Sendable {
    let api: LiveAPI
    let games: GameStore
    let players: PlayerStore
    let device: DeviceIDStore

    /// - Returns: the current game of the server, once control has passed.
    func send(_ id: UUID, token: String) async -> (state: LiveState, passed: RemoteGame?) {
        guard let file = try? await games.load(id), let claim = file.handingOver,
            let deviceID = try? device.id()
        else { return (.scoring, nil) }
        let roster = (try? await players.load()) ?? PlayerRoster()
        let upload = GameUpload(file, deviceID: deviceID, roster: roster)
        guard let reply = try? await api.handOver(upload, claim: claim, token: token) else {
            return (.handingOver, nil)
        }
        // "Keep scoring here" can have come while the request was on its way.
        let isStillWanted = (try? await games.load(id))?.handingOver == claim
        switch reply {
        case .handedOver(let current):
            await confirm(upload, current: current)
            guard isStillWanted else { return (.scoring, nil) }
            try? await games.releaseControl(id)
            return (.watching(isLive: true, scorer: nil), current)
        case .saved(let current):
            await confirm(upload, current: current)
            try? await games.endHandover(id)
        case .noClaim:
            try? await games.endHandover(id)
        case .rejected:
            try? await games.keepScoring(id)
        case .unauthorized, .fault:
            return (isStillWanted ? .handingOver : .scoring, nil)
        }
        return (.scoring, nil)
    }

    private func confirm(_ upload: GameUpload, current: RemoteGame?) async {
        let version = current?.game == upload.game ? current?.version : nil
        try? await games.markConfirmed(upload.game.id, edit: upload.editCounter, version: version)
    }
}
