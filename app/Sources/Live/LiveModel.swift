import Foundation
import HeartsCore
import Observation

/// What the open game shows about the other phones. `LiveEngine` decides what happens.
@MainActor @Observable
final class LiveModel {
    private(set) var states: [Game.ID: LiveState] = [:]
    private(set) var problems: [Game.ID: LiveProblem] = [:]

    private let scorebook: Scorebook
    /// `nil` when the build has no sign-in settings.
    private let engine = AppServices.live
    private var followed: Game.ID?

    init(scorebook: Scorebook) {
        self.scorebook = scorebook
    }

    /// Checks these games until the task is cancelled. The first is the one in view, and a
    /// request for an earlier one is dropped.
    func follow(_ ids: [Game.ID]) async {
        if let followed, followed != ids.first { await engine?.cancelTakeOver(followed) }
        followed = ids.first
        guard let engine else { return }
        await withTaskGroup(of: Void.self) { group in
            for id in ids {
                group.addTask { await self.listen(to: id, of: engine) }
            }
        }
    }

    private func listen(to id: Game.ID, of engine: LiveEngine) async {
        for await report in engine.follow(id) {
            await show(report, of: id)
        }
    }

    func takeOver(_ id: Game.ID) async {
        problems[id] = nil
        guard let engine else {
            problems[id] = .signedOut
            return
        }
        await show(engine.takeOver(id), of: id)
    }

    /// A paused game of another phone is claimed first. With no server, it resumes here and the
    /// server keeps both sets of rounds.
    func resume(_ id: Game.ID) async {
        await takeOver(id)
        switch problems[id] {
        case nil where states[id] == .scoring: break
        case .signedOut?, .noConnection?, .notOnServer?: await engine?.cancelTakeOver(id)
        default: return
        }
        problems[id] = nil
        scorebook.change(id) { try $0.resume() }
    }

    func cancelTakeOver(_ id: Game.ID) async {
        await engine?.cancelTakeOver(id)
        states[id] = nil
        problems[id] = nil
    }

    func keepScoring(_ id: Game.ID) async {
        guard let engine else { return }
        await show(engine.keepScoring(id), of: id)
    }

    private func show(_ report: LiveReport, of id: Game.ID) async {
        await scorebook.apply(report.changes)
        let isNews = states[id] != report.state
        if isNews || report.problem != nil { problems[id] = report.problem }
        states[id] = report.state
        // Who scores can change with no change of the game.
        if isNews { await scorebook.refresh(id) }
    }
}
