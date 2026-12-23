import Foundation
import HeartsCore
import XCTest

private let api = URL(string: "https://api.example.com")!

/// Ann scores a game with one round, and Ben has seen it.
private struct Table {
    let server = FakeServer()
    let ann: Phone
    let ben: Phone
    let id: UUID

    init(paused: Bool = false) async throws {
        ann = Phone(server)
        ben = Phone(server, token: "session-2")
        let game = try await ann.startGame(rounds: 1)
        if paused { try await ann.change(game.id) { try $0.pause() } }
        _ = await ann.sync.sync(.saved)
        _ = await ben.sync.sync(.appOpened)
        id = game.id
    }

    /// Ann's handover succeeds, but she never has the reply.
    func loseTheHandoverReply() async {
        _ = await ben.live.takeOver(id)
        await server.cut("handover", afterTheServer: true)
        _ = await ann.live.check(id)
        _ = await ben.live.check(id)
    }

    /// Ann chose "Keep scoring here" after a handover that had succeeded.
    func keepScoringApart() async throws {
        await loseTheHandoverReply()
        await server.mend()
        _ = await ann.live.keepScoring(id)
        try await ann.addRound(id)
        try await ben.addRound(id)
        _ = await ben.sync.sync(.saved)
        _ = await ann.sync.sync(.saved)
    }

    func history(_ phone: Phone) -> GameHistory {
        GameHistory(
            baseURL: api, transport: server, tokens: phone.tokens, games: phone.games, device: phone.device)
    }

    /// Ann's phone shows what the server shows, and scores nothing.
    func assertAnnFollows(file: StaticString = #filePath, line: UInt = #line) async throws {
        let copy = try await ann.file(id)
        let current = await server.current(id)
        XCTAssertEqual(copy.game, current, file: file, line: line)
        XCTAssertFalse(copy.controlsGame, file: file, line: line)
    }
}

extension FakeServer {
    /// Some version of the game is exactly this one.
    fileprivate func holds(_ game: Game) -> Bool {
        versions.contains { $0.game == game }
    }
}

private func correctFirstRound(_ game: inout Game) throws {
    try game.correct(
        Round(
            id: game.rounds[0].id, hearts: [game.players[1]: 13], queenHolder: game.players[1]))
}

/// Fault 1.
final class LostHandoverReplyTests: XCTestCase {
    private func saveBeforeTheResend(_ apply: (inout Game) throws -> Void) async throws {
        let table = try await Table()
        await table.loseTheHandoverReply()
        // An editor that was open saves, and the phone is offline.
        await table.server.goOffline()
        let mine = try await table.ann.change(table.id, apply)
        await table.server.goOffline(false)
        await table.server.mend()

        _ = await table.ann.live.check(table.id)

        let isStored = await table.server.holds(mine)
        XCTAssertTrue(isStored, "the save of the old scorer is discarded")
        let file = try await table.ann.file(table.id)
        XCTAssertTrue(file.isKeptAside, "the person is not told")
        _ = await table.ann.live.check(table.id)
        try await table.assertAnnFollows()
    }

    func testARoundSavedBeforeTheHandoverIsSentAgainIsKept() async throws {
        try await saveBeforeTheResend { try $0.add(roundOf($0)) }
    }

    func testACorrectionSavedBeforeTheHandoverIsSentAgainIsKept() async throws {
        try await saveBeforeTheResend(correctFirstRound)
    }
}

/// Fault 2.
final class OldScorerFollowsTests: XCTestCase {
    func testAPausedPhoneFollowsACorrectionOfTheNewScorer() async throws {
        let table = try await Table(paused: true)
        _ = await table.ben.live.takeOver(table.id)
        try await table.ben.change(table.id) {
            try $0.resume()
            try correctFirstRound(&$0)
        }
        _ = await table.ben.sync.sync(.saved)

        _ = await table.ann.live.reconcile()

        try await table.assertAnnFollows()
    }

    func testAPhoneThatKeptScoringFollowsOnceItPauses() async throws {
        let table = try await Table()
        try await table.keepScoringApart()
        let mine = try await table.ann.change(table.id) { try $0.pause() }
        _ = await table.ann.sync.sync(.saved)

        _ = await table.ann.live.check(table.id)

        try await table.assertAnnFollows()
        let isStored = await table.server.holds(mine)
        XCTAssertTrue(isStored)
    }

    func testAPhoneThatKeptScoringFollowsAGameThatTheNewScorerFinished() async throws {
        let table = try await Table()
        try await table.keepScoringApart()
        try await table.ben.change(table.id) { try $0.end(countingResult: true) }
        _ = await table.ben.sync.sync(.saved)

        _ = await table.ann.live.check(table.id)

        try await table.assertAnnFollows()
    }

    func testASaveFromAnOpenEditorAfterATakeOverIsKeptAndThePhoneFollows() async throws {
        let table = try await Table()
        _ = await table.ben.live.takeOver(table.id)
        _ = await table.ann.live.check(table.id)
        _ = await table.ben.live.check(table.id)

        let mine = try await table.ann.change(table.id, correctFirstRound)
        _ = await table.ann.sync.sync(.saved)
        _ = await table.ann.live.check(table.id)

        let isStored = await table.server.holds(mine)
        XCTAssertTrue(isStored)
        try await table.assertAnnFollows()
        let file = try await table.ann.file(table.id)
        XCTAssertTrue(file.isKeptAside)
    }
}

/// Fault 3.
final class LostResumeReplyTests: XCTestCase {
    func testAResumeWhoseReplyIsLostStillUpdatesTheSharedGame() async throws {
        let table = try await Table(paused: true)
        await table.server.cut("claim", afterTheServer: true)
        let report = await table.ben.live.takeOver(table.id)
        XCTAssertEqual(report.problem, .noConnection)
        // As the "Resume game" button does with no answer.
        await table.ben.live.cancelTakeOver(table.id)
        try await table.ben.change(table.id) { try $0.resume() }
        await table.server.mend()

        for _ in 0..<2 {
            let mine = try await table.ben.addRound(table.id)
            let sync = await table.ben.sync.sync(.saved)

            XCTAssertEqual(sync.status.waiting, 0)
            let current = await table.server.current(table.id)
            XCTAssertEqual(current, mine)
        }
        let file = try await table.ben.file(table.id)
        XCTAssertFalse(file.isKeptAside)
    }
}

/// Fault 4.
final class UseVersionControlTests: XCTestCase {
    func testAVersionOfAGameInPlayIsOnlyChosenByItsScorer() async throws {
        let table = try await Table()
        let first = try await table.history(table.ann).versions(of: table.id).versions[0]
        let game = try await table.ann.addRound(table.id)
        _ = await table.ann.sync.sync(.saved)
        let list = try await table.history(table.ben).versions(of: table.id)

        do {
            try await table.history(table.ben).use(first, at: list.version)
            XCTFail("no error")
        } catch {
            XCTAssertEqual(error as? HistoryError, .notController)
        }
        let current = await table.server.current(table.id)
        XCTAssertEqual(current, game)
    }
}

/// Faults 5 and 6.
final class FollowedGameTests: XCTestCase {
    /// What the app does while it is in front.
    private func checkFollowedGames(_ phone: Phone, open: UUID?) async throws {
        let files = try await phone.games.loadAll().files
        let targets = LiveTargets.choose(
            open: open, games: files.map(\.game),
            scores: { game in files.contains { $0.game.id == game.id && $0.scoresHere } },
            handingOver: Set(files.filter(\.isHandingOver).map(\.game.id)))
        for id in targets { _ = await phone.live.check(id) }
    }

    func testTheScorerAnswersATakeOverWhileAnotherGameIsOpen() async throws {
        let table = try await Table()
        let other = try await table.ben.startGame(rounds: 1)
        _ = await table.ben.sync.sync(.saved)
        _ = await table.ann.sync.sync(.appOpened)
        _ = await table.ben.live.takeOver(table.id)

        try await checkFollowedGames(table.ann, open: other.id)
        let taken = await table.ben.live.check(table.id)

        XCTAssertEqual(taken.state, .scoring)
    }

    func testAHandoverThatWasLeftIsFinishedWhileAnotherGameIsOpen() async throws {
        let table = try await Table()
        _ = await table.ben.live.takeOver(table.id)
        await table.server.cut("handover")
        _ = await table.ann.live.check(table.id)
        await table.server.mend()

        try await checkFollowedGames(table.ann, open: nil)

        let file = try await table.ann.file(table.id)
        XCTAssertFalse(file.isHandingOver)
    }
}

/// Fault 7.
final class UploadRetryTests: XCTestCase {
    func testAFailedUploadIsTriedAgainAFewTimesWhileTheAppIsOpen() async throws {
        let server = FakeServer()
        let phone = Phone(server)
        _ = try await phone.startGame(rounds: 1)
        await server.goOffline()

        var report = await phone.sync.sync(.saved)
        var retries = 0
        while let time = report.retryAt, retries < 10 {
            XCTAssertGreaterThan(time, phone.clock.time)
            phone.clock.time = time
            retries += 1
            report = await phone.sync.sync(.retry)
        }

        XCTAssertEqual(retries, 3)
        // A new change starts the retries again, and a retry that gets through sends the game.
        report = await phone.sync.sync(.saved)
        XCTAssertNotNil(report.retryAt)
        await server.goOffline(false)
        report = await phone.sync.sync(.retry)
        XCTAssertEqual(report.status, SyncStatus(waiting: 0))
        XCTAssertNil(report.retryAt)
    }
}

/// Fault 8.
final class MergeInOneGameTests: XCTestCase {
    func testPlayersWhoSharedAGameDoNotStopOtherMergesInThatGame() throws {
        var roster = PlayerRoster()
        let ids = try ["Ann", "Annie", "Cat", "Kit", "Dan"].map { try roster.add(name: $0).id }
        let game = try Game(players: Array(ids.prefix(3)) + [ids[4]])
        var played = game
        try played.add(roundOf(played))
        try played.end(countingResult: true)
        // Annie is Ann, although both sat in this game. Cat is Kit.
        let merges = [
            PlayerMerge(id: "1", from: ids[1], into: ids[0]), PlayerMerge(id: "2", from: ids[2], into: ids[3]),
        ]

        let statistics = Statistics(games: [played], merges: merges)

        XCTAssertEqual(statistics.player(ids[3])?.record.games, 1)
        XCTAssertNil(statistics.player(ids[2]))
        XCTAssertEqual(statistics.player(ids[0])?.record.games, 1)
        XCTAssertEqual(statistics.player(ids[1])?.record.games, 1)
    }
}