import Foundation
import HeartsCore
import Observation

/// Starts a sync at the right times and shows its result. `SyncEngine` decides what happens.
@MainActor @Observable
final class SyncModel {
    /// Nil until the games are counted.
    private(set) var status: SyncStatus?

    private let scorebook: Scorebook
    private let games = AppServices.gameStore
    /// `nil` when the build has no sign-in settings. Then the app only counts the waiting games.
    private let engine: SyncEngine?
    private var retry: Task<Void, Never>?

    init(scorebook: Scorebook) {
        self.scorebook = scorebook
        engine = AppServices.signIn.map {
            SyncEngine(
                baseURL: $0.apiBaseURL, transport: URLSessionTransport(), tokens: KeychainSessionTokenStore(),
                games: AppServices.gameStore, players: AppServices.playerStore, device: AppServices.deviceID)
        }
        scorebook.onGameSaved = { [weak self] in
            Task { await self?.run(.saved) }
        }
    }

    func run(_ trigger: SyncTrigger) async {
        guard scorebook.isLoaded else { return }
        await count()
        guard let engine else { return }
        // Not before the load: it makes the data folder, and sample data goes into a new folder only.
        Self.keepDeviceIDOffBackups()
        let report = await engine.sync(trigger)
        await scorebook.apply(report.changes)
        // The public list does not say who scores, so a claim of a paused game is checked here.
        if trigger != .saved && trigger != .retry, let live = AppServices.live {
            await scorebook.apply(live.reconcile())
        }
        await note(report.status)
        schedule(report.retryAt)
    }

    /// Runs until the app stops, and syncs each time the network returns.
    func watchNetwork() async {
        var wasConnected = true
        for await isConnected in NetworkConnections.updates() {
            if isConnected && !wasConnected { await run(.networkReturned) }
            wasConnected = isConnected
        }
    }

    /// The line changes at once, also while an upload waits for the network.
    private func count() async {
        guard let waiting = try? await games.loadAll().unsent.count else { return }
        status = SyncStatus(waiting: waiting, refused: status?.refused ?? 0, hold: status?.hold)
    }

    private func note(_ new: SyncStatus) async {
        let isNews = new != status && (new.hold != nil || new.refused > 0) && new.waiting > 0
        status = new
        if isNews { try? await AppServices.log.record(.gamesHeld(new)) }
    }

    private func schedule(_ time: Date?) {
        retry?.cancel()
        guard let time else { return }
        retry = Task { [weak self] in
            try? await Task.sleep(for: .seconds(max(1, time.timeIntervalSinceNow)))
            if !Task.isCancelled { await self?.run(.retry) }
        }
    }

    /// A phone that is restored from a backup must not pass for the phone that made the backup.
    private static func keepDeviceIDOffBackups() {
        guard (try? AppServices.deviceID.id()) != nil else { return }
        var url = AppServices.deviceID.url
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try? url.setResourceValues(values)
    }
}
