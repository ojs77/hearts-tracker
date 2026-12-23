import Foundation

/// Keeps the phone and the server in step. Scoring never waits for it, and it works with the
/// files only, so a stopped app continues where it was.
public actor SyncEngine {
    /// The waits before a failed upload is tried again. After the last one, the next save, start
    /// or return of the network tries again.
    private static let retryWaits: [TimeInterval] = [5, 30, 120]
    private let uploader: GameUploader
    private let downloader: GameDownloader
    private let games: GameStore
    private let now: @Sendable () -> Date
    private var state = GameUploader.State()
    private var lastPass: Task<SyncReport, Never>?
    private var retries = 0

    public init(
        baseURL: URL, transport: any APITransport, tokens: any SessionTokenStore,
        games: GameStore, players: PlayerStore, device: DeviceIDStore,
        now: @escaping @Sendable () -> Date = { Date() }
    ) {
        let api = SyncAPI(baseURL: baseURL, transport: transport)
        uploader = GameUploader(
            api: api, tokens: tokens, games: games, players: players, device: device, now: now)
        downloader = GameDownloader(api: api, games: games, players: players, now: now)
        self.games = games
        self.now = now
    }

    /// Passes run one after the other, so each game has one upload at a time.
    public func sync(_ trigger: SyncTrigger) async -> SyncReport {
        let previous = lastPass
        let pass = Task {
            _ = await previous?.value
            return await self.run(trigger)
        }
        lastPass = pass
        return await pass.value
    }

    private func run(_ trigger: SyncTrigger) async -> SyncReport {
        state.limits.begin(trigger)
        if trigger != .retry { retries = 0 }
        // A copy, because an actor's own property cannot be passed into an async call.
        var current = state
        var changes = SyncChanges()
        let hold = await uploader.run(&current, &changes)
        if trigger.downloads && hold != .unreachable {
            await downloader.run(&current.limits, &changes)
        }
        state = current

        let unsent = (try? await games.loadAll().unsent) ?? []
        let status = SyncStatus(
            waiting: unsent.count, refused: unsent.filter { current.isRefused($0) }.count, hold: hold)
        let retryAt = current.limits.uploadsWaitUntil(now()) ?? retryTime(after: hold, waiting: unsent.count)
        return SyncReport(status: status, changes: changes, retryAt: retryAt)
    }

    private func retryTime(after hold: SyncHold?, waiting: Int) -> Date? {
        guard hold == .unreachable || hold == .serverFault, waiting > 0, retries < Self.retryWaits.count
        else { return nil }
        retries += 1
        return now().addingTimeInterval(Self.retryWaits[retries - 1])
    }
}
