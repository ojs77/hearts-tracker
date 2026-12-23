import Foundation
import HeartsCore
import XCTest

/// Task 3.4 on the phone: changes to shared history, side versions and the account link.
final class HistoryTests: XCTestCase {
    private func history(_ phone: Phone) -> GameHistory {
        GameHistory(
            baseURL: URL(string: "https://api.example.com")!, transport: phone.server, tokens: phone.tokens,
            games: phone.games, device: phone.device)
    }

    private func finishedGame(on phone: Phone) async throws -> Game {
        let started = try await phone.startGame(rounds: 2)
        let game = try await phone.change(started.id) { try $0.end(countingResult: true) }
        _ = await phone.sync.sync(.saved)
        return game
    }

    private func corrected(_ game: Game, round: Int = 0) throws -> Game {
        var game = game
        try game.correct(
            Round(id: game.rounds[round].id, hearts: [game.players[3]: 13], queenHolder: game.players[0]))
        return game
    }

    private func assertThrows(
        _ expected: HistoryError, _ work: () async throws -> Void, line: UInt = #line
    ) async {
        do {
            try await work()
            XCTFail("no error", line: line)
        } catch {
            XCTAssertEqual(error as? HistoryError, expected, line: line)
        }
    }

    func testAnUploadedFinishedGameIsNoLongerEditedOnThePhoneOnly() async throws {
        let server = FakeServer()
        let phone = Phone(server)
        let started = try await phone.startGame(rounds: 2)
        try await phone.change(started.id) { try $0.end(countingResult: true) }
        var file = try await phone.file(started.id)
        XCTAssertFalse(file.isSettled)

        let report = await phone.sync.sync(.saved)

        XCTAssertEqual(report.changes.confirmed, [started.id])
        file = try await phone.file(started.id)
        XCTAssertTrue(file.isSettled)
        XCTAssertFalse(ScoringAccess(controlsGame: true, status: file.game.status, isSettled: true).canCorrect)
    }

    func testACorrectionReachesTheServerAndThePhone() async throws {
        let server = FakeServer()
        let phone = Phone(server)
        let game = try await finishedGame(on: phone)
        let base = try await history(phone).open(game.id)
        let new = try corrected(base.game)

        try await history(phone).correct(base, to: new)

        let current = await server.current(game.id)
        XCTAssertEqual(current, new)
        let file = try await phone.file(game.id)
        XCTAssertEqual(file.game, new)
        XCTAssertFalse(file.isWaitingForUpload)
        XCTAssertFalse(file.controlsGame)
    }

    func testTwoCorrectionsAtTheSameTimeLoseNothing() async throws {
        let server = FakeServer()
        let phone = Phone(server)
        let other = Phone(server, token: "session-2")
        let game = try await finishedGame(on: phone)
        let mine = try await history(phone).open(game.id)
        let theirs = try await history(other).open(game.id)
        let first = try corrected(mine.game, round: 0)
        let second = try corrected(theirs.game, round: 1)
        try await history(phone).correct(mine, to: first)

        await assertThrows(.changed) { try await history(other).correct(theirs, to: second) }

        let copy = try await other.file(game.id)
        XCTAssertEqual(copy.game, first)
        let kept = await server.versions.contains { $0.game == second }
        XCTAssertTrue(kept)
    }

    func testACorrectionThatReopensGivesThisPhoneTheGame() async throws {
        let server = FakeServer()
        let phone = Phone(server)
        let other = Phone(server, token: "session-2")
        let game = try await finishedGame(on: phone)
        let base = try await history(other).open(game.id)
        let reopened = try reopenedForTest(base.game)

        try await history(other).correct(base, to: reopened)

        var file = try await other.file(game.id)
        XCTAssertTrue(file.controlsGame)
        XCTAssertFalse(file.isWaitingForUpload)
        let next = try await other.addRound(game.id)
        _ = await other.sync.sync(.saved)
        let current = await server.current(game.id)
        XCTAssertEqual(current, next)
        let sides = await server.sideCount(game.id)
        XCTAssertEqual(sides, 0)
        file = try await other.file(game.id)
        XCTAssertFalse(file.isKeptAside)
    }

    /// A game that is in play again, as a reopen after a correction gives it.
    private func reopenedForTest(_ game: Game) throws -> Game {
        let encoder = JSONEncoder()
        let data = try encoder.encode(game)
        var object = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        object["status"] = "active"
        object["endedAt"] = nil
        return try JSONDecoder().decode(Game.self, from: JSONSerialization.data(withJSONObject: object))
    }

    func testADeletedGameIsHiddenAndOnlyTheOwnerRestoresIt() async throws {
        let server = FakeServer()
        let phone = Phone(server)
        let other = Phone(server, token: "session-2")
        let game = try await finishedGame(on: phone)

        try await history(other).delete(try await history(other).open(game.id))
        _ = await phone.sync.sync(.refresh)

        var shown = try await phone.games.loadAll().visible
        XCTAssertEqual(shown, [])
        await assertThrows(.notAdmin) { _ = try await history(other).deletedGames() }
        await assertThrows(.notAdmin) { try await history(other).restore(game.id) }

        let deleted = try await history(phone).deletedGames()
        XCTAssertEqual(deleted.map(\.game), [game])
        try await history(phone).restore(game.id)

        shown = try await phone.games.loadAll().visible
        XCTAssertEqual(shown.map(\.game), [game])
    }

    func testASideVersionFromTheListBecomesTheGame() async throws {
        let server = FakeServer()
        let phone = Phone(server)
        let other = Phone(server, token: "session-2")
        let game = try await finishedGame(on: phone)
        let mine = try await history(phone).open(game.id)
        let theirs = try await history(other).open(game.id)
        try await history(phone).correct(mine, to: try corrected(mine.game, round: 0))
        let second = try corrected(theirs.game, round: 1)
        await assertThrows(.changed) { try await history(other).correct(theirs, to: second) }

        let list = try await history(other).versions(of: game.id)
        let side = try XCTUnwrap(list.versions.first { $0.isSide })
        XCTAssertEqual(side.game, second)
        try await history(other).use(side, at: list.version)

        let current = await server.current(game.id)
        XCTAssertEqual(current, second)
        let file = try await other.file(game.id)
        XCTAssertEqual(file.game, second)
    }

    func testAFinishedVersionReplacesTheGameThatThisPhoneStillPlays() async throws {
        let server = FakeServer()
        let phone = Phone(server)
        let other = Phone(server, token: "session-2")
        let game = try await phone.startGame(rounds: 1)
        try await phone.change(game.id) { try $0.pause() }
        _ = await phone.sync.sync(.saved)
        _ = await other.sync.sync(.appOpened)
        try await other.change(game.id) { try $0.resume() }
        let finished = try await other.change(game.id) { try $0.end(countingResult: true) }
        _ = await other.sync.sync(.saved)
        let list = try await history(phone).versions(of: game.id)
        let side = try XCTUnwrap(list.versions.first { $0.isSide })

        try await history(phone).use(side, at: list.version)

        let file = try await phone.file(game.id)
        XCTAssertEqual(file.game, finished)
        XCTAssertFalse(file.controlsGame)
    }

    func testAGameWithUnsentEditsIsNotChangedOnTheServer() async throws {
        let server = FakeServer()
        let phone = Phone(server)
        let game = try await finishedGame(on: phone)
        let base = try await history(phone).open(game.id)
        try await phone.change(game.id) { try $0 = self.corrected($0, round: 1) }

        await assertThrows(.notUploaded) { try await history(phone).delete(base) }

        let current = await server.current(game.id)
        XCTAssertEqual(current, game)
    }

    func testWithoutAConnectionNothingChanges() async throws {
        let server = FakeServer()
        let phone = Phone(server)
        let game = try await finishedGame(on: phone)
        let base = try await history(phone).open(game.id)
        await server.goOffline()

        await assertThrows(.unreachable) { try await history(phone).delete(base) }

        let file = try await phone.file(game.id)
        XCTAssertFalse(file.isDeleted)
    }

    func testAResumedCopyThatBecomesASideVersionIsReportedUntilItIsRead() async throws {
        let server = FakeServer()
        let phone = Phone(server)
        let other = Phone(server, token: "session-2")
        let game = try await phone.startGame(rounds: 1)
        try await phone.change(game.id) { try $0.pause() }
        _ = await phone.sync.sync(.saved)
        _ = await other.sync.sync(.appOpened)
        try await other.change(game.id) { try $0.resume() }

        _ = await other.sync.sync(.saved)

        var file = try await other.restarted().file(game.id)
        XCTAssertTrue(file.isKeptAside)
        let scorer = try await phone.file(game.id)
        XCTAssertFalse(scorer.isKeptAside)

        try await other.games.dismissKeptAside(game.id)
        file = try await other.file(game.id)
        XCTAssertFalse(file.isKeptAside)
    }

    func testThisIsMeLinksTheAccountToAPlayer() async throws {
        let server = FakeServer()
        let phone = Phone(server)
        let game = try await finishedGame(on: phone)
        func session(_ phone: Phone) -> AccountSession {
            AccountSession(
                baseURL: URL(string: "https://api.example.com")!, transport: server, tokens: phone.tokens)
        }

        var account = try await session(phone).link(game.players[0])
        XCTAssertEqual(account.playerId, game.players[0])

        do {
            _ = try await session(Phone(server, token: "session-2")).link(game.players[0])
            XCTFail("no error")
        } catch {
            XCTAssertEqual(error as? AccountError, .playerTaken)
        }

        account = try await session(phone).unlink()
        XCTAssertNil(account.playerId)
    }
}
