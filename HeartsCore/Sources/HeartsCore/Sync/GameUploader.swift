import Foundation

/// Sends the waiting games, one at a time.
struct GameUploader {
    /// More edits than this during one pass wait for the next pass.
    private static let maximumSends = 5
    /// These can be cured with no change of the game, so they are tried again after a restart.
    private static let passingReasons: Set<String> = ["schema_version", "unknown_player"]

    let api: SyncAPI
    let tokens: any SessionTokenStore
    let games: GameStore
    let players: PlayerStore
    let device: DeviceIDStore
    let now: @Sendable () -> Date

    /// The state that lasts from one pass to the next.
    struct State {
        var limits = SyncLimits()
        /// Refusals that are not kept in the game file.
        var refused: [UUID: Int] = [:]

        func isRefused(_ file: GameFile) -> Bool {
            file.isRefused || refused[file.game.id] == file.editCounter
        }
    }

    /// - Returns: why games still wait, or `nil`.
    func run(_ state: inout State, _ changes: inout SyncChanges) async -> SyncHold? {
        guard let token = try? tokens.load() else { return .signedOut }
        if state.limits.isBlocked { return .blocked }
        if let until = state.limits.uploadsWaitUntil(now()) { return .limited(until: until) }
        guard let library = try? await games.loadAll(), let deviceID = try? device.id() else { return nil }
        // Without a readable player file the server still takes games whose players it knows.
        let roster = (try? await players.load()) ?? PlayerRoster()

        var hold: SyncHold?
        for waiting in library.unsent.reversed() {
            var file = waiting
            var sends = 0
            while file.isWaitingForUpload, !state.isRefused(file), sends < Self.maximumSends {
                sends += 1
                let upload = GameUpload(file, deviceID: deviceID, roster: roster)
                let reply: UploadReply
                do {
                    reply = try await api.upload(upload, token: token)
                } catch {
                    return .unreachable
                }
                switch reply {
                case .oldNumber(let current, let numbers):
                    if (try? await games.adopt(numbers, for: file.game.id, holding: current.game)) == true,
                        let renumbered = try? await games.load(file.game.id)
                    {
                        file = renumbered
                        continue
                    }
                    // Rounds are missing here, so the upload stays apart like any other.
                    guard (try? await games.markConfirmed(
                        file.game.id, edit: file.editCounter, version: nil, keptAside: true)) != nil,
                        let saved = try? await games.load(file.game.id)
                    else { return hold }
                    file = saved
                    if !changes.confirmed.contains(file.game.id) { changes.confirmed.append(file.game.id) }
                    continue
                case .saved(let current, let keptAside):
                    // Only the version with this same game counts as seen. A correction on the
                    // server must still look newer to the download.
                    let version = current?.game == upload.game ? current?.version : nil
                    let confirm: Void? = try? await games.markConfirmed(
                        file.game.id, edit: file.editCounter, version: version, keptAside: keptAside)
                    guard confirm != nil, let saved = try? await games.load(file.game.id)
                    else { return hold }
                    file = saved
                    if !changes.confirmed.contains(file.game.id) { changes.confirmed.append(file.game.id) }
                    continue
                case .refused(let reason):
                    if Self.passingReasons.contains(reason) {
                        state.refused[file.game.id] = file.editCounter
                    } else {
                        try? await games.markRefused(file.game.id, edit: file.editCounter)
                    }
                case .fault:
                    hold = .serverFault
                case .unauthorized:
                    // A new sign-in can have replaced the token during the request.
                    if (try? tokens.load()) == token { try? tokens.delete() }
                    return .signedOut
                case .blocked:
                    state.limits.block()
                    return .blocked
                case .limited(let seconds, let allRequests):
                    state.limits.wait(seconds: seconds, allRequests: allRequests, from: now())
                    return state.limits.uploadsWaitUntil(now()).map { .limited(until: $0) }
                }
                break
            }
        }
        return hold
    }
}
