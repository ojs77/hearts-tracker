import Foundation
import HeartsCore
import XCTest

/// The scorer's phone and a friend's phone, with one game that both can see.
private struct Table {
    let server = FakeServer()
    let ann: Phone
    let ben: Phone
    let game: Game

    init(rounds: Int = 1, paused: Bool = false) async throws {
        ann = Phone(server)
        ben = Phone(server, token: "session-2")
        var game = try await ann.startGame(rounds: rounds)
        if paused { game = try await ann.change(game.id) { try $0.pause() } }
        _ = await ann.sync.sync(.saved)
        _ = await ben.sync.sync(.appOpened)
        self.game = game
    }
}

private func assertNoRoundLost(
    _ server: FakeServer, _ games: Game..., file: StaticString = #filePath, line: UInt = #line
) async {
    for game in games {
        let stored = await server.storedRounds(game.id)
        XCTAssertTrue(
            Set(game.rounds.map(\.id)).isSubset(of: stored), "a round is not on the server", file: file, line: line)
    }
}

private func assertState(
    _ report: LiveReport, _ state: LiveState, file: StaticString = #filePath, line: UInt = #line
) {
    XCTAssertEqual(report.state, state, file: file, line: line)
}

private let watching = LiveState.watching(isLive: true, scorer: nil)
private let asking = LiveState.asking(scorer: nil, isTakingLong: false)

extension Phone {
    fileprivate func scores(_ id: UUID) async throws -> Bool {
        try await file(id).scoresHere
    }

    fileprivate func rounds(_ id: UUID) async throws -> Int {
        try await file(id).game.rounds.count
    }
}

final class LiveViewTests: XCTestCase {
    func testANewRoundShowsOnASecondPhoneWithinFiveSeconds() async throws {
        let table = try await Table()
        let id = table.game.id
        let started = Date()

        for await report in table.ben.live.follow(id) {
            if report.changes.games.first?.rounds.count == 2 { break }
            if try await table.ann.rounds(id) == 1 {
                try await table.ann.addRound(id)
                _ = await table.ann.sync.sync(.saved)
            }
            XCTAssertLessThan(Date().timeIntervalSince(started), 5)
        }

        XCTAssertLessThan(Date().timeIntervalSince(started), 5)
        let seen = try await table.ben.rounds(id)
        XCTAssertEqual(seen, 2)
    }

    func testAViewerFollowsWithoutAnAccountAndSaysWhenItCannot() async throws {
        let table = try await Table()
        table.ben.tokens.token = nil
        let game = try await table.ann.addRound(table.game.id)
        _ = await table.ann.sync.sync(.saved)

        let seen = await table.ben.live.check(game.id)
        await table.server.goOffline()
        let lost = await table.ben.live.check(game.id)

        assertState(seen, watching)
        XCTAssertEqual(seen.changes.games, [game])
        assertState(lost, .watching(isLive: false, scorer: nil))
    }

    func testTheNoticeNamesTheScorer() {
        let name: (PlayerID) -> String = { _ in "Ann" }
        let ann = PlayerID(rawValue: "p1")

        XCTAssertEqual(LiveState.watching(isLive: true, scorer: ann).notice(name), "Ann is scoring")
        XCTAssertEqual(watching.notice(name), "Another phone scores this game.")
        XCTAssertEqual(LiveState.asking(scorer: ann, isTakingLong: false).notice(name), "Waiting for Ann's phone")
        XCTAssertEqual(
            LiveState.asking(scorer: ann, isTakingLong: true).notice(name), "Ask Ann to unlock their phone")
        XCTAssertEqual(
            LiveState.asking(scorer: nil, isTakingLong: true).notice(name), "Ask the scorer to unlock their phone")
    }
}

final class TakeOverTests: XCTestCase {
    func testANormalHandoverMovesTheGameAndLosesNoRound() async throws {
        let table = try await Table()
        let id = table.game.id
        // A round that only the scorer's phone has.
        let before = try await table.ann.addRound(id)

        let asked = await table.ben.live.takeOver(id)
        let handed = await table.ann.live.check(id)
        let taken = await table.ben.live.check(id)

        assertState(asked, asking)
        assertState(handed, watching)
        assertState(taken, .scoring)
        let annScores = try await table.ann.scores(id)
        let benScores = try await table.ben.scores(id)
        XCTAssertFalse(annScores)
        XCTAssertTrue(benScores)
        let received = try await table.ben.file(id).game
        XCTAssertEqual(received, before)

        let after = try await table.ben.addRound(id)
        _ = await table.ben.sync.sync(.saved)
        _ = await table.ann.live.check(id)

        let sides = await table.server.sideCount(id)
        XCTAssertEqual(sides, 0)
        let current = await table.server.current(id)
        XCTAssertEqual(current, after)
        let seen = try await table.ann.file(id).game
        XCTAssertEqual(seen, after)
        await assertNoRoundLost(table.server, before, after)
    }

    func testAGameCanBeHandedBack() async throws {
        let table = try await Table()
        let id = table.game.id
        _ = await table.ben.live.takeOver(id)
        _ = await table.ann.live.check(id)
        _ = await table.ben.live.check(id)

        _ = await table.ann.live.takeOver(id)
        _ = await table.ben.live.check(id)
        let back = await table.ann.live.check(id)

        assertState(back, .scoring)
        let game = try await table.ann.addRound(id)
        _ = await table.ann.sync.sync(.saved)
        let current = await table.server.current(id)
        XCTAssertEqual(current, game)
    }

    func testALockedScorerKeepsTheGameUntilThePhoneWakes() async throws {
        let table = try await Table()
        let id = table.game.id
        _ = await table.ben.live.takeOver(id)

        table.ben.clock.time += 7
        await table.server.pass(7)
        let waiting = await table.ben.live.check(id)

        assertState(waiting, .asking(scorer: nil, isTakingLong: true))
        let benScores = try await table.ben.scores(id)
        XCTAssertFalse(benScores)

        // The locked phone scored a round with no network. It wakes and hands over.
        let game = try await table.ann.addRound(id)
        _ = await table.ann.live.check(id)
        let taken = await table.ben.live.check(id)

        assertState(taken, .scoring)
        let received = try await table.ben.file(id).game
        XCTAssertEqual(received, game)
        await assertNoRoundLost(table.server, game)
    }

    func testARequestThatIsCancelledOrOldGetsNothing() async throws {
        let table = try await Table()
        let id = table.game.id

        _ = await table.ben.live.takeOver(id)
        await table.ben.live.cancelTakeOver(id)
        let cancelled = await table.ann.live.check(id)
        let after = await table.ben.live.check(id)

        assertState(cancelled, .scoring)
        assertState(after, watching)

        _ = await table.ben.live.takeOver(id)
        await table.server.pass(16)
        let old = await table.ann.live.check(id)
        assertState(old, .scoring)
    }

    func testOnlyOnePhoneAsksAtATime() async throws {
        let table = try await Table()
        let third = Phone(table.server, token: "session-2")
        _ = await third.sync.sync(.appOpened)
        _ = await table.ben.live.takeOver(table.game.id)

        let report = await third.live.takeOver(table.game.id)

        assertState(report, watching)
        XCTAssertEqual(report.problem, .anotherPhoneAsked)
    }

    func testTakingOverNeedsAnAccountAndAConnection() async throws {
        let table = try await Table()
        table.ben.tokens.token = nil
        let signedOut = await table.ben.live.takeOver(table.game.id)
        table.ben.tokens.token = "session-2"
        await table.server.goOffline()
        let offline = await table.ben.live.takeOver(table.game.id)

        XCTAssertEqual(signedOut.problem, .signedOut)
        XCTAssertEqual(offline.problem, .noConnection)
    }

    func testARequestWhoseReplyIsLostStillGetsTheGame() async throws {
        let table = try await Table()
        let id = table.game.id
        await table.server.cut("claim", afterTheServer: true)
        _ = await table.ben.live.takeOver(id)
        await table.server.mend()

        _ = await table.ann.live.check(id)
        let taken = await table.ben.live.check(id)

        assertState(taken, .scoring)
    }
}

final class DroppedHandoverTests: XCTestCase {
    func testAHandoverThatDoesNotReachTheServerWaitsAndThenCompletes() async throws {
        let table = try await Table()
        let id = table.game.id
        let game = try await table.ann.addRound(id)
        _ = await table.ben.live.takeOver(id)
        await table.server.cut("handover")

        let dropped = await table.ann.live.check(id)

        assertState(dropped, .handingOver)
        let scores = try await table.ann.scores(id)
        XCTAssertFalse(scores)
        // The app is stopped and opened again, and it is still handing over.
        let reopened = table.ann.restarted()
        let still = await reopened.live.check(id)
        assertState(still, .handingOver)

        await table.server.mend()
        let done = await reopened.live.check(id)
        let taken = await table.ben.live.check(id)

        assertState(done, watching)
        assertState(taken, .scoring)
        let received = try await table.ben.file(id).game
        XCTAssertEqual(received, game)
        await assertNoRoundLost(table.server, game)
    }

    func testAHandoverWithALostReplyCompletesOnBothPhones() async throws {
        let table = try await Table()
        let id = table.game.id
        _ = await table.ben.live.takeOver(id)
        await table.server.cut("handover", afterTheServer: true)

        let dropped = await table.ann.live.check(id)
        let taken = await table.ben.live.check(id)
        await table.server.mend()
        let done = await table.ann.live.check(id)

        assertState(dropped, .handingOver)
        assertState(taken, .scoring)
        assertState(done, watching)
        let versions = await table.server.versionCount(id)
        XCTAssertEqual(versions, 2)
    }

    func testKeepScoringAfterAHandoverThatSucceededKeepsTheLaterRounds() async throws {
        let table = try await Table()
        let id = table.game.id
        _ = await table.ben.live.takeOver(id)
        await table.server.cut("handover", afterTheServer: true)
        _ = await table.ann.live.check(id)
        _ = await table.ben.live.check(id)
        await table.server.mend()

        let kept = await table.ann.live.keepScoring(id)
        let mine = try await table.ann.addRound(id)
        let theirs = try await table.ben.addRound(id)
        _ = await table.ben.sync.sync(.saved)
        let report = await table.ann.sync.sync(.saved)
        let later = await table.ann.live.check(id)

        assertState(kept, .scoring)
        assertState(later, .keptApart)
        XCTAssertEqual(report.status.waiting, 0)
        let current = await table.server.current(id)
        XCTAssertEqual(current, theirs)
        let own = try await table.ann.file(id).game
        XCTAssertEqual(own, mine)
        await assertNoRoundLost(table.server, mine, theirs)
    }

    func testKeepScoringBeforeTheServerHeardKeepsControl() async throws {
        let table = try await Table()
        let id = table.game.id
        _ = await table.ben.live.takeOver(id)
        await table.server.cut("handover")
        _ = await table.ann.live.check(id)

        _ = await table.ann.live.keepScoring(id)
        await table.server.mend()
        let game = try await table.ann.addRound(id)
        _ = await table.ann.sync.sync(.saved)
        let later = await table.ann.live.check(id)

        assertState(later, .scoring)
        let current = await table.server.current(id)
        XCTAssertEqual(current, game)
        let sides = await table.server.sideCount(id)
        XCTAssertEqual(sides, 0)
    }
}

final class PausedClaimTests: XCTestCase {
    func testAPausedGameIsClaimedAtOnceAndTheOldPhoneFollows() async throws {
        let table = try await Table(paused: true)
        let id = table.game.id
        await table.server.goOffline()
        await table.server.goOffline(false)

        let taken = await table.ben.live.takeOver(id)
        try await table.ben.change(id) { try $0.resume() }
        let game = try await table.ben.addRound(id)
        _ = await table.ben.sync.sync(.saved)
        let changes = await table.ann.live.reconcile()

        assertState(taken, .scoring)
        XCTAssertEqual(changes.games, [game])
        let scores = try await table.ann.scores(id)
        XCTAssertFalse(scores)
        let sides = await table.server.sideCount(id)
        XCTAssertEqual(sides, 0)
        await assertNoRoundLost(table.server, game)
    }

    func testRoundsThatTheOldPhoneAddedOfflineStayOnItAndOnTheServer() async throws {
        let table = try await Table(paused: true)
        let id = table.game.id
        _ = await table.ben.live.takeOver(id)
        try await table.ann.change(id) { try $0.resume() }
        let mine = try await table.ann.addRound(id)
        _ = await table.ann.sync.sync(.networkReturned)

        let report = await table.ann.live.check(id)

        assertState(report, .keptApart)
        let own = try await table.ann.file(id).game
        XCTAssertEqual(own, mine)
        await assertNoRoundLost(table.server, mine)
    }

    func testRoundsThatAreNotUploadedAreNotReplacedByATakeOver() async throws {
        let table = try await Table(paused: true)
        let id = table.game.id
        try await table.ben.change(id) { try $0.resume() }
        let mine = try await table.ben.addRound(id)

        let report = await table.ben.live.takeOver(id)

        XCTAssertEqual(report.problem, .roundsToUpload)
        let own = try await table.ben.file(id).game
        XCTAssertEqual(own, mine)
    }
}
