import Foundation

/// The live view and take-over. The open game is checked every few seconds: a viewer sees new
/// rounds, and the scoring phone sees who asks for the game.
public actor LiveEngine {
    public static let interval = Duration.seconds(3)
    /// After this time the scorer's phone is taken to be locked or offline.
    private static let patience: TimeInterval = 6

    private let api: LiveAPI
    private let tokens: any SessionTokenStore
    private let games: GameStore
    private let device: DeviceIDStore
    private let watcher: GameWatcher
    private let handover: ScorerHandover
    private let now: @Sendable () -> Date

    /// Games that this phone asked for, and since when.
    private var asked: [UUID: Date] = [:]
    /// The scorer of a watched game, and the server version at which it was asked.
    private var scorers: [UUID: (version: Int?, player: PlayerID?)] = [:]

    public init(
        baseURL: URL, transport: any APITransport, tokens: any SessionTokenStore,
        games: GameStore, players: PlayerStore, device: DeviceIDStore,
        now: @escaping @Sendable () -> Date = { Date() }
    ) {
        let api = LiveAPI(baseURL: baseURL, transport: transport)
        self.api = api
        self.tokens = tokens
        self.games = games
        self.device = device
        watcher = GameWatcher(api: api, games: games, players: players)
        handover = ScorerHandover(api: api, games: games, players: players, device: device)
        self.now = now
    }

    /// Checks the game now and then again after each interval, until the caller stops listening.
    public nonisolated func follow(_ id: UUID, every interval: Duration = LiveEngine.interval)
        -> AsyncStream<LiveReport>
    {
        AsyncStream { continuation in
            let checks = Task {
                while !Task.isCancelled {
                    continuation.yield(await self.check(id))
                    try? await Task.sleep(for: interval)
                }
                continuation.finish()
            }
            continuation.onTermination = { _ in checks.cancel() }
        }
    }

    public func check(_ id: UUID) async -> LiveReport {
        guard let file = try? await games.load(id) else { return LiveReport(state: idle(id)) }
        if file.handingOver != nil { return await sendHandover(id) }
        if asked[id] != nil { return await waitForGame(id) }
        if file.controlsGame { return await checkAsScorer(file) }
        return await watch(file)
    }

    public func takeOver(_ id: UUID) async -> LiveReport {
        guard (try? tokens.load()) != nil else { return await report(id, problem: .signedOut) }
        if (try? await games.load(id))?.isWaitingForUpload == true {
            return await report(id, problem: .roundsToUpload)
        }
        asked[id] = now()
        return await claim(id)
    }

    public func cancelTakeOver(_ id: UUID) async {
        guard asked.removeValue(forKey: id) != nil,
            let token = try? tokens.load(), let deviceID = try? device.id()
        else { return }
        try? await api.cancel(id, device: deviceID, token: token)
    }

    /// The user chose "Keep scoring here" during a handover.
    public func keepScoring(_ id: UUID) async -> LiveReport {
        try? await games.keepScoring(id)
        return LiveReport(state: .scoring)
    }

    /// Checks every game in play that this phone controls, so that a claim of a paused game shows.
    public func reconcile() async -> SyncChanges {
        var changes = SyncChanges()
        let files = (try? await games.loadAll().visible) ?? []
        for file in files where file.controlsGame && file.game.status.isInPlay {
            let found = await check(file.game.id).changes
            changes.games += found.games
            changes.players += found.players
        }
        return changes
    }

    // MARK: Scoring

    private func checkAsScorer(_ file: GameFile) async -> LiveReport {
        let id = file.game.id
        guard file.game.status.isInPlay, let token = try? tokens.load(), let deviceID = try? device.id(),
            let control = try? await api.control(id, device: deviceID, token: token)
        else { return LiveReport(state: .scoring) }
        if control.controls {
            guard let claim = control.claim, claim.id != file.keptClaim,
                (try? await games.beginHandover(id, claim: claim.id)) != nil
            else { return LiveReport(state: .scoring) }
            return await sendHandover(id)
        }
        return await follow(serverGameOf: file)
    }

    /// Another phone controls the server's game. The copy here follows it as soon as the server
    /// has everything of this phone, unless the person still scores here something that the
    /// server's game does not show.
    private func follow(serverGameOf file: GameFile) async -> LiveReport {
        let id = file.game.id
        guard let remote = try? await api.game(id),
            let fresh = try? await games.load(id), !fresh.isWaitingForUpload,
            !scoresApart(fresh, from: remote.game.game),
            (try? await games.releaseControl(id)) != nil
        else { return LiveReport(state: .keptApart) }
        var report = await look(at: id)
        // The file changed hands, so the screen reads it again, also with no new content.
        if report.changes.games.isEmpty, let released = try? await games.load(id) {
            report.changes.games = [released.game]
        }
        return report
    }

    /// Both games are still in play here and there, and the person wants this one.
    private func scoresApart(_ file: GameFile, from server: Game) -> Bool {
        guard file.game.status == .active, server.status.isInPlay else { return false }
        return file.keptClaim != nil || !file.game.rounds.allSatisfy(server.rounds.contains)
    }

    private func sendHandover(_ id: UUID) async -> LiveReport {
        guard let token = try? tokens.load() else { return LiveReport(state: .handingOver) }
        let outcome = await handover.send(id, token: token)
        var report = LiveReport(state: outcome.state)
        if outcome.passed != nil { report.changes = await watcher.look(at: id).changes }
        // The file changed hands, so the screen reads it again.
        let isChanged = outcome.passed != nil || outcome.keptAside
        if isChanged, report.changes.games.isEmpty, let file = try? await games.load(id) {
            report.changes.games = [file.game]
        }
        return report
    }

    // MARK: Watching

    private func watch(_ file: GameFile) async -> LiveReport {
        let id = file.game.id
        guard file.game.status.isInPlay else { return LiveReport(state: idle(id)) }
        return await look(at: id)
    }

    private func look(at id: UUID) async -> LiveReport {
        let sight = await watcher.look(at: id)
        let scorer = sight.isLive ? await scorer(of: id) : scorers[id]?.player
        return LiveReport(state: .watching(isLive: sight.isLive, scorer: scorer), changes: sight.changes)
    }

    /// Asked again only after the game changed.
    private func scorer(of id: UUID) async -> PlayerID? {
        let version = (try? await games.load(id))?.serverVersion
        if let known = scorers[id], known.version == version { return known.player }
        guard let token = try? tokens.load(), let deviceID = try? device.id(),
            let control = try? await api.control(id, device: deviceID, token: token)
        else { return scorers[id]?.player }
        let player = control.scorer.playerId.map { PlayerID(rawValue: $0) }
        scorers[id] = (version, player)
        return player
    }

    private func idle(_ id: UUID) -> LiveState {
        .watching(isLive: false, scorer: scorers[id]?.player)
    }

    // MARK: Asking

    private func waitForGame(_ id: UUID) async -> LiveReport {
        let sight = await watcher.look(at: id)
        var report = LiveReport(state: asking(id))
        if let token = try? tokens.load(), let deviceID = try? device.id(),
            let control = try? await api.control(id, device: deviceID, token: token)
        {
            scorers[id] = (nil, control.scorer.playerId.map { PlayerID(rawValue: $0) })
            // A new claim gives the game when it is ours, is paused, or the request is gone.
            if control.controls || control.status == GameStatus.paused.rawValue || control.claim == nil {
                report = await claim(id)
            } else if control.claim?.yours == true {
                report = LiveReport(state: asking(id))
            } else {
                report = await stopAsking(id, problem: .anotherPhoneAsked)
            }
        }
        report.changes.players += sight.changes.players
        if report.changes.games.isEmpty { report.changes.games = sight.changes.games }
        return report
    }

    private func claim(_ id: UUID) async -> LiveReport {
        guard let token = try? tokens.load(), let deviceID = try? device.id() else {
            return await stopAsking(id, problem: .signedOut)
        }
        // A lost reply can leave a request on the server, so the phone goes on asking.
        guard let reply = try? await api.claim(id, device: deviceID, token: token) else {
            return LiveReport(state: asking(id), problem: .noConnection)
        }
        switch reply {
        case .waiting:
            return LiveReport(state: asking(id))
        case .refused(let problem):
            return await stopAsking(id, problem: problem)
        case .granted(let remote, let scorerNumber, let editCounter):
            // The names first, for a game that this phone has not seen.
            let players = await watcher.look(at: id).changes.players
            let taken = try? await games.takeControl(
                remote.game, version: remote.version, scorerNumber: scorerNumber, editCounter: editCounter)
            guard taken == true else { return await stopAsking(id, problem: .roundsToUpload) }
            asked[id] = nil
            var report = LiveReport(state: .scoring)
            report.changes.games = [remote.game]
            report.changes.players = players
            return report
        }
    }

    private func asking(_ id: UUID) -> LiveState {
        let isTakingLong = asked[id].map { now().timeIntervalSince($0) >= Self.patience } ?? false
        return .asking(scorer: scorers[id]?.player, isTakingLong: isTakingLong)
    }

    private func stopAsking(_ id: UUID, problem: LiveProblem) async -> LiveReport {
        asked[id] = nil
        return await report(id, problem: problem)
    }

    private func report(_ id: UUID, problem: LiveProblem) async -> LiveReport {
        let scores = (try? await games.load(id))?.scoresHere == true
        return LiveReport(state: scores ? .scoring : .watching(isLive: true, scorer: scorers[id]?.player), problem: problem)
    }
}
