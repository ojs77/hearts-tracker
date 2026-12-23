import Foundation
import HeartsCore
import XCTest

/// Corrections, delete and restore on the server (task 3.4) reach the phone that had control.
final class SyncHistoryTests: XCTestCase {
    /// A finished game that the phone scored and uploaded.
    private func finishedGame(on phone: Phone) async throws -> Game {
        let started = try await phone.startGame(rounds: 2)
        return try await phone.change(started.id) { try $0.end(countingResult: true) }
    }

    private func corrected(_ game: Game) throws -> Game {
        var game = game
        try game.correct(
            Round(id: game.rounds[0].id, hearts: [game.players[3]: 13], queenHolder: game.players[0]))
        return game
    }

    private func visible(_ phone: Phone) async throws -> [UUID] {
        try await phone.games.loadAll().visible.map(\.game.id)
    }

    func testTheScorersPhoneTakesACorrectionOfAFinishedGameAndGivesUpControl() async throws {
        let server = FakeServer()
        let phone = Phone(server)
        let game = try await finishedGame(on: phone)
        _ = await phone.sync.sync(.saved)
        let new = try corrected(game)
        await server.correct(new)

        let report = await phone.sync.sync(.refresh)

        XCTAssertEqual(report.changes.games, [new])
        let file = try await phone.file(game.id)
        XCTAssertEqual(file.game, new)
        XCTAssertFalse(file.controlsGame)
        XCTAssertFalse(file.isWaitingForUpload)
        XCTAssertEqual(file.scorerNumber, 0)
    }

    func testACorrectionMadeBeforeALostReplyWasRepeatedStillArrives() async throws {
        let server = FakeServer()
        let phone = Phone(server)
        let game = try await finishedGame(on: phone)
        await server.loseReplies(1)
        _ = await phone.sync.sync(.saved)
        let new = try corrected(game)
        await server.correct(new)

        _ = await phone.sync.sync(.appOpened)

        let file = try await phone.file(game.id)
        XCTAssertEqual(file.game, new)
    }

    func testAnUnsentEditIsUploadedBeforeTheCorrectionReplacesIt() async throws {
        let server = FakeServer()
        let phone = Phone(server)
        let game = try await finishedGame(on: phone)
        _ = await phone.sync.sync(.saved)
        let theirs = try corrected(game)
        await server.correct(theirs)
        let mine = try await phone.change(game.id) {
            try $0.correct(
                Round(id: $0.rounds[1].id, hearts: [$0.players[2]: 13], queenHolder: $0.players[2]))
        }

        _ = await phone.sync.sync(.networkReturned)

        let sides = await server.sideCount(game.id)
        XCTAssertEqual(sides, 1)
        let stored = await server.versions.contains { $0.game == mine }
        XCTAssertTrue(stored)
        let file = try await phone.file(game.id)
        XCTAssertEqual(file.game, theirs)
    }

    func testADeletedGameIsHiddenAndComesBackWhenItIsRestored() async throws {
        let server = FakeServer()
        let phone = Phone(server)
        let other = Phone(server, token: "session-2")
        let game = try await finishedGame(on: phone)
        _ = await phone.sync.sync(.saved)
        _ = await other.sync.sync(.appOpened)
        await server.delete(game.id)

        for device in [phone, other] {
            let report = await device.sync.sync(.refresh)
            XCTAssertEqual(report.changes.removed, [game.id])
            let shown = try await visible(device)
            XCTAssertEqual(shown, [])
            // The file stays on the phone.
            let file = try await device.file(game.id)
            XCTAssertEqual(file.game, game)
        }

        await server.restore(game.id)
        _ = await phone.sync.sync(.refresh)
        let shown = try await visible(phone)
        XCTAssertEqual(shown, [game.id])
    }

    func testADeletedGameWithAnUnsentEditStaysUntilTheEditIsOnTheServer() async throws {
        let server = FakeServer()
        let phone = Phone(server)
        let game = try await finishedGame(on: phone)
        _ = await phone.sync.sync(.saved)
        await server.delete(game.id)
        let mine = try await phone.change(game.id) {
            $0 = try self.corrected($0)
        }
        await server.refuseUploads(500, "")

        _ = await phone.sync.sync(.refresh)
        var shown = try await visible(phone)
        XCTAssertEqual(shown, [game.id])

        await server.acceptUploads()
        _ = await phone.sync.sync(.refresh)
        shown = try await visible(phone)
        XCTAssertEqual(shown, [])
        let stored = await server.versions.contains { $0.game == mine }
        XCTAssertTrue(stored)
    }
}
