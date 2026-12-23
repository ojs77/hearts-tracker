import Foundation
import HeartsCore
import XCTest

/// Where changes to shared history (task 3.4) meet the live view and take-over (step 5).
final class LiveHistoryTests: XCTestCase {
    private let server = FakeServer()

    private func history(_ phone: Phone) -> GameHistory {
        GameHistory(
            baseURL: URL(string: "https://api.example.com")!, transport: server, tokens: phone.tokens,
            games: phone.games, device: phone.device)
    }

    /// Ann scores a game with one round. Ben has seen it.
    private func table() async throws -> (ann: Phone, ben: Phone, id: UUID) {
        let ann = Phone(server)
        let ben = Phone(server, token: "session-2")
        let game = try await ann.startGame(rounds: 1)
        _ = await ann.sync.sync(.saved)
        _ = await ben.sync.sync(.appOpened)
        return (ann, ben, game.id)
    }

    func testAHandoverThatTheServerKeptApartIsToldToTheScorer() async throws {
        let (ann, ben, id) = try await table()
        let game = try await ann.addRound(id)
        _ = await ben.live.takeOver(id)
        await server.cut("handover")
        _ = await ann.live.check(id)
        // A change on the server ends Ann's control before her handover arrives.
        let current = await server.current(id)
        await server.correct(current!)
        await server.mend()

        let report = await ann.live.check(id)

        let file = try await ann.file(id)
        XCTAssertTrue(file.isKeptAside)
        // The screen reads the file again, so that it shows the notice.
        XCTAssertEqual(report.changes.games, [game])
        let stored = await server.storedRounds(id)
        XCTAssertTrue(Set(game.rounds.map(\.id)).isSubset(of: stored))
    }

    func testAVersionChosenHereForgetsAnOlderKeepScoringHere() async throws {
        let (ann, ben, id) = try await table()
        _ = await ben.live.takeOver(id)
        await server.cut("handover")
        _ = await ann.live.check(id)
        _ = await ann.live.keepScoring(id)
        await ben.live.cancelTakeOver(id)
        await server.mend()
        try await ann.addRound(id)
        _ = await ann.sync.sync(.saved)
        // Ann chooses the earlier version, which gives her the game anew.
        let list = try await history(ann).versions(of: id)
        try await history(ann).use(list.versions[1], at: list.version)
        try await ann.change(id) { try $0.pause() }
        _ = await ann.sync.sync(.saved)

        _ = await ben.live.takeOver(id)
        let report = await ann.live.check(id)

        XCTAssertEqual(report.state, .watching(isLive: true, scorer: nil))
        let file = try await ann.file(id)
        XCTAssertFalse(file.controlsGame)
    }

    func testAVersionChosenDuringAHandoverEndsTheHandover() async throws {
        let (ann, ben, id) = try await table()
        _ = await ben.live.takeOver(id)
        await server.cut("handover")
        _ = await ann.live.check(id)

        // Without the handover the phone has nothing that the server lacks.
        let list = try await history(ann).versions(of: id)
        try await history(ann).use(list.versions[0], at: list.version)

        let file = try await ann.file(id)
        XCTAssertTrue(file.scoresHere)
    }

    func testWatchingAGameKeepsTheMergesOfThePhone() async throws {
        let (ann, ben, id) = try await table()
        let ids = try await ann.seat(["Ann", "Ben", "Eve"])
        var roster = try await ben.players.load()
        roster.add(PlayerMerge(id: "merge-1", from: ids[2], into: ids[0]))
        try await ben.players.save(roster)

        _ = await ben.live.check(id)

        let after = try await ben.players.load()
        XCTAssertEqual(after.merges.map(\.id), ["merge-1"])
    }

    func testADeletedGameIsNotLiveAndCannotBeTakenOver() async throws {
        let (ann, ben, id) = try await table()
        try await ann.change(id) { try $0.end(countingResult: true) }
        _ = await ann.sync.sync(.saved)
        await server.delete(id)

        let report = await ben.live.takeOver(id)

        XCTAssertNotEqual(report.state, .scoring)
        let file = try await ben.file(id)
        XCTAssertFalse(file.controlsGame)
    }
}
