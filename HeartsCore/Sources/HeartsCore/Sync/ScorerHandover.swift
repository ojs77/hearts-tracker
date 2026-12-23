import Foundation

/// The scoring phone's side of a take-over: it sends everything and gives up the game in one step.
/// Until the server answers, the file says "handing over", also after a restart.
struct ScorerHandover: Sendable {
    let api: LiveAPI
    let games: GameStore
    let players: PlayerStore
    let device: DeviceIDStore

    struct Outcome {
        let state: LiveState
        /// The current game of the server, once control has passed.
        var passed: RemoteGame?
        /// The server kept the rounds apart, so the person must be told.
        var keptAside = false
    }

    func send(_ id: UUID, token: String) async -> Outcome {
        guard let file = try? await games.load(id), let claim = file.handingOver,
            let deviceID = try? device.id()
        else { return Outcome(state: .scoring) }
        let roster = (try? await players.load()) ?? PlayerRoster()
        let upload = GameUpload(file, deviceID: deviceID, roster: roster)
        guard let reply = try? await api.handOver(upload, claim: claim, token: token) else {
            return Outcome(state: .handingOver)
        }
        // "Keep scoring here" can have come while the request was on its way.
        let isStillWanted = (try? await games.load(id))?.handingOver == claim
        switch reply {
        case .handedOver(let current, let keptAside):
            await confirm(upload, current: current, keptAside: keptAside)
            guard isStillWanted else { return Outcome(state: .scoring, keptAside: keptAside) }
            try? await games.releaseControl(id)
            return Outcome(state: .watching(isLive: true, scorer: nil), passed: current, keptAside: keptAside)
        case .saved(let current, let keptAside, let lostControl):
            await confirm(upload, current: current, keptAside: keptAside)
            guard lostControl, isStillWanted else {
                try? await games.endHandover(id)
                return Outcome(state: .scoring, keptAside: keptAside)
            }
            // The phone wanted to give the game up, and the server has given it away already.
            try? await games.releaseControl(id)
            return Outcome(state: .watching(isLive: true, scorer: nil), keptAside: true)
        case .noClaim:
            try? await games.endHandover(id)
        case .rejected:
            try? await games.keepScoring(id)
        case .unauthorized, .fault:
            return Outcome(state: isStillWanted ? .handingOver : .scoring)
        }
        return Outcome(state: .scoring)
    }

    private func confirm(_ upload: GameUpload, current: RemoteGame?, keptAside: Bool) async {
        let version = current?.game == upload.game ? current?.version : nil
        try? await games.markConfirmed(
            upload.game.id, edit: upload.editCounter, version: version, keptAside: keptAside)
    }
}
