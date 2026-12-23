import Foundation
import HeartsCore
import XCTest

/// The sync cases of the plan, with simulated phones and a server that follows the contract.
final class SyncCaseTests: XCTestCase {
    private func assertNoRoundLost(
        _ server: FakeServer, _ game: Game, file: StaticString = #filePath, line: UInt = #line
    ) async {
        let stored = await server.storedRounds(game.id)
        XCTAssertTrue(
            Set(game.rounds.map(\.id)).isSubset(of: stored), "a round is not on the server", file: file,
            line: line)
    }

    func testRoundsScoredOfflineUploadWhenTheNetworkReturns() async throws {
        let server = FakeServer()
        let phone = Phone(server)
        await server.goOffline()
        var game = try await phone.startGame()
        for _ in 0..<5 {
            game = try await phone.addRound(game.id)
            let report = await phone.sync.sync(.saved)
            XCTAssertEqual(report.status.waiting, 1)
            XCTAssertEqual(report.status.hold, .unreachable)
        }

        await server.goOffline(false)
        let report = await phone.sync.sync(.networkReturned)

        XCTAssertEqual(report.status, SyncStatus(waiting: 0))
        let current = await server.current(game.id)
        XCTAssertEqual(current, game)
        await assertNoRoundLost(server, game)
    }

    func testALostReplyIsSentAgainAndMakesNoSecondVersion() async throws {
        let server = FakeServer()
        let phone = Phone(server)
        let game = try await phone.startGame(rounds: 2)
        await server.loseReplies(1)

        let lost = await phone.sync.sync(.saved)
        XCTAssertEqual(lost.status.waiting, 1)
        let again = await phone.sync.sync(.saved)

        XCTAssertEqual(again.status.waiting, 0)
        let count = await server.versionCount(game.id)
        XCTAssertEqual(count, 1)
        await assertNoRoundLost(server, game)
    }

    func testAnAppStoppedBetweenSaveAndUploadSendsTheGameWhenItOpensAgain() async throws {
        let server = FakeServer()
        let phone = Phone(server)
        let game = try await phone.startGame(rounds: 3)

        let reopened = phone.restarted()
        let report = await reopened.sync.sync(.appOpened)

        XCTAssertEqual(report.status.waiting, 0)
        let current = await server.current(game.id)
        XCTAssertEqual(current, game)
    }

    func testARoundSavedDuringAnUploadIsSentToo() async throws {
        let server = FakeServer()
        let phone = Phone(server)
        let game = try await phone.startGame(rounds: 1)
        await server.beforeNextReply { try await phone.addRound(game.id) }

        let report = await phone.sync.sync(.saved)

        XCTAssertEqual(report.status.waiting, 0)
        let current = await server.current(game.id)
        XCTAssertEqual(current?.rounds.count, 2)
        let file = try await phone.file(game.id)
        XCTAssertEqual(file.confirmedEdit, file.editCounter)
    }

    func testTwoPhonesCanCreateAPlayerOfTheSameNameOffline() async throws {
        let server = FakeServer()
        let first = Phone(server)
        let second = Phone(server, token: "session-2")
        await server.goOffline()
        let one = try await first.startGame(["Sam", "Ben", "Cat", "Dan"], rounds: 2)
        let two = try await second.startGame(["Sam", "Eve", "Fay", "Gus"], rounds: 3)
        await server.goOffline(false)

        _ = await first.sync.sync(.networkReturned)
        _ = await second.sync.sync(.networkReturned)
        _ = await first.sync.sync(.appOpened)

        for phone in [first, second] {
            let library = try await phone.games.loadAll()
            XCTAssertEqual(Set(library.files.map(\.game.id)), [one.id, two.id])
            let roster = try await phone.players.load()
            XCTAssertEqual(roster.players.filter { $0.name == "Sam" }.count, 2)
            XCTAssertEqual(roster.regulars.filter { $0.name == "Sam" }.count, 1)
            for file in library.files {
                XCTAssertTrue(file.game.players.allSatisfy { roster.name(of: $0) != nil })
            }
        }
        await assertNoRoundLost(server, one)
        await assertNoRoundLost(server, two)
    }

    func testAPausedGameResumedOfflineOnItsOwnPhoneIsAccepted() async throws {
        let server = FakeServer()
        let phone = Phone(server)
        var game = try await phone.startGame(rounds: 1)
        game = try await phone.change(game.id) { try $0.pause() }
        _ = await phone.sync.sync(.saved)

        await server.goOffline()
        try await phone.change(game.id) { try $0.resume() }
        game = try await phone.addRound(game.id)
        _ = await phone.sync.sync(.saved)
        await server.goOffline(false)
        _ = await phone.sync.sync(.networkReturned)

        let current = await server.current(game.id)
        XCTAssertEqual(current, game)
        let sides = await server.sideCount(game.id)
        XCTAssertEqual(sides, 0)
    }

    func testAPausedGameResumedOfflineOnASecondPhoneBecomesASideVersion() async throws {
        let server = FakeServer()
        let owner = Phone(server)
        let other = Phone(server, token: "session-2")
        var game = try await owner.startGame(rounds: 1)
        game = try await owner.change(game.id) { try $0.pause() }
        _ = await owner.sync.sync(.saved)
        _ = await other.sync.sync(.appOpened)

        await server.goOffline()
        try await other.change(game.id) { try $0.resume() }
        let theirs = try await other.addRound(game.id)
        try await owner.change(game.id) { try $0.resume() }
        let mine = try await owner.addRound(game.id)
        await server.goOffline(false)
        _ = await owner.sync.sync(.networkReturned)
        let report = await other.sync.sync(.networkReturned)

        XCTAssertEqual(report.status.waiting, 0)
        let current = await server.current(game.id)
        XCTAssertEqual(current, mine)
        let sides = await server.sideCount(game.id)
        XCTAssertEqual(sides, 1)
        await assertNoRoundLost(server, mine)
        await assertNoRoundLost(server, theirs)
        // The second phone keeps its own rounds, also after later downloads.
        _ = await other.sync.sync(.refresh)
        let kept = try await other.file(game.id)
        XCTAssertEqual(kept.game, theirs)
        XCTAssertTrue(kept.controlsGame)
        XCTAssertEqual(kept.scorerNumber, 0)
    }

    func testADownloadNeverChangesAControlledOrUnsentGame() async throws {
        let server = FakeServer()
        let owner = Phone(server)
        let other = Phone(server, token: "session-2")
        var game = try await owner.startGame(rounds: 1)
        _ = await owner.sync.sync(.saved)
        _ = await other.sync.sync(.appOpened)

        game = try await owner.addRound(game.id)
        await server.refuseUploads(500, "")
        let report = await owner.sync.sync(.appOpened)

        XCTAssertEqual(report.changes.games, [])
        let mine = try await owner.file(game.id)
        XCTAssertEqual(mine.game, game)
        XCTAssertTrue(mine.isWaitingForUpload)

        // The copy of the other phone follows the server.
        await server.acceptUploads()
        _ = await owner.sync.sync(.saved)
        let update = await other.sync.sync(.refresh)

        XCTAssertEqual(update.changes.games, [game])
        let copy = try await other.file(game.id)
        XCTAssertEqual(copy.game, game)
        XCTAssertFalse(copy.controlsGame)
        XCTAssertFalse(copy.isWaitingForUpload)
    }

    func testADownloadNeverAppliesAnOlderVersionOrABadRecordOrReplacesAnUnreadableFile() async throws {
        let server = FakeServer()
        let owner = Phone(server)
        let other = Phone(server, token: "session-2")
        let good = try await owner.startGame(rounds: 1)
        let hidden = try await owner.startGame(rounds: 1)
        _ = await owner.sync.sync(.saved)
        await server.addBadRecord(#"{"id":"x","version":1,"schemaVersion":1,"game":{}}"#)
        let url = other.games.fileURL(for: hidden.id)
        try FileManager.default.createDirectory(
            at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data("damaged".utf8).write(to: url)

        let report = await other.sync.sync(.appOpened)

        XCTAssertEqual(report.changes.games, [good])
        XCTAssertEqual(try Data(contentsOf: url), Data("damaged".utf8))
        let older = try await owner.file(good.id).game
        var newer = older
        try newer.add(roundOf(newer))
        await server.replaceCurrent(newer)
        _ = await other.sync.sync(.refresh)
        let applied = try await other.file(good.id)
        XCTAssertEqual(applied.game, newer)
        let oldVersion = try await other.games.apply(download: older, version: 1)
        XCTAssertFalse(oldVersion)
        let after = try await other.file(good.id)
        XCTAssertEqual(after.game, newer)
    }

    func testAPlayerMergedWhileAPhoneIsOfflineLosesNoRound() async throws {
        let server = FakeServer()
        let owner = Phone(server)
        var game = try await owner.startGame(rounds: 1)
        _ = await owner.sync.sync(.saved)
        await server.goOffline()
        game = try await owner.addRound(game.id)
        await server.goOffline(false)
        await server.addMerge(game.players[0], into: game.players[1])

        let report = await owner.sync.sync(.networkReturned)

        XCTAssertEqual(report.status, SyncStatus(waiting: 0))
        let current = await server.current(game.id)
        XCTAssertEqual(current, game)
        let names = try await owner.names()
        XCTAssertEqual(names, ["Ann", "Ben", "Cat", "Dan"])
        await assertNoRoundLost(server, game)
    }
}

/// Refusals, limits, and the parts that the sync needs on the phone.
final class SyncRuleTests: XCTestCase {
    func testAPhoneThatNeverSignedInScoresAndKeepsTheGamesWaiting() async throws {
        let server = FakeServer()
        let phone = Phone(server, token: nil)
        let game = try await phone.startGame(rounds: 4)

        let report = await phone.sync.sync(.appOpened)

        XCTAssertEqual(report.status, SyncStatus(waiting: 1, hold: .signedOut))
        let uploads = await server.uploads
        XCTAssertTrue(uploads.isEmpty)

        phone.tokens.token = "session-1"
        let signedIn = await phone.sync.sync(.signedIn)
        XCTAssertEqual(signedIn.status.waiting, 0)
        let current = await server.current(game.id)
        XCTAssertEqual(current, game)
    }

    func testAnEndedSessionIsRemovedAndTheGameWaitsForANewSignIn() async throws {
        let server = FakeServer()
        let phone = Phone(server)
        _ = try await phone.startGame(rounds: 1)
        _ = try await phone.startGame(rounds: 1)
        await server.endSessions()

        let report = await phone.sync.sync(.appOpened)

        XCTAssertEqual(report.status, SyncStatus(waiting: 2, hold: .signedOut))
        XCTAssertNil(phone.tokens.token)
        let uploads = await server.uploads
        XCTAssertEqual(uploads.count, 1)
        let downloads = await server.downloads
        XCTAssertEqual(downloads.count, 1)
        XCTAssertNil(downloads.first?.headers["Authorization"])

        await server.openSession("session-3")
        phone.tokens.token = "session-3"
        let again = await phone.sync.sync(.signedIn)
        XCTAssertEqual(again.status.waiting, 0)
    }

    func testABlockedAccountKeepsTheSessionAndStopsUploading() async throws {
        let server = FakeServer()
        let phone = Phone(server)
        let game = try await phone.startGame(rounds: 1)
        _ = try await phone.startGame(rounds: 1)
        await server.block()

        let report = await phone.sync.sync(.appOpened)
        try await phone.addRound(game.id)
        let later = await phone.sync.sync(.saved)

        XCTAssertEqual(report.status, SyncStatus(waiting: 2, hold: .blocked))
        XCTAssertEqual(later.status.hold, .blocked)
        XCTAssertEqual(phone.tokens.token, "session-1")
        let uploads = await server.uploads
        XCTAssertEqual(uploads.count, 1)
        let downloads = await server.downloads
        XCTAssertEqual(downloads.count, 1)

        await server.block(false)
        let opened = await phone.sync.sync(.appOpened)
        XCTAssertEqual(opened.status.waiting, 0)
    }

    func testALimitStopsTheRequestsForTheTimeThatTheServerGives() async throws {
        let server = FakeServer()
        let phone = Phone(server)
        _ = try await phone.startGame(rounds: 1)
        await server.refuseUploads(429, #"{"error":"write_limit"}"#, headers: ["retry-after": "600"])

        let report = await phone.sync.sync(.appOpened)

        let until = phone.clock.time.addingTimeInterval(600)
        XCTAssertEqual(report.status, SyncStatus(waiting: 1, hold: .limited(until: until)))
        XCTAssertEqual(report.retryAt, until)
        await server.acceptUploads()
        phone.clock.time += 599
        _ = await phone.sync.sync(.appOpened)
        var uploads = await server.uploads
        XCTAssertEqual(uploads.count, 1)
        phone.clock.time += 2
        let later = await phone.sync.sync(.retry)
        uploads = await server.uploads
        XCTAssertEqual(uploads.count, 2)
        XCTAssertEqual(later.status, SyncStatus(waiting: 0))
    }

    func testTooManyRequestsAlsoStopsTheDownloads() async throws {
        let server = FakeServer()
        let phone = Phone(server)
        _ = try await phone.startGame(rounds: 1)
        await server.refuseUploads(429, #"{"error":"too_many_requests"}"#, headers: ["retry-after": "60"])

        _ = await phone.sync.sync(.appOpened)
        _ = await phone.sync.sync(.refresh)

        let requests = await server.requests
        XCTAssertEqual(requests.count, 1)
    }

    func testARefusedGameIsNotSentAgainUntilItChanges() async throws {
        let server = FakeServer()
        let phone = Phone(server)
        let game = try await phone.startGame(rounds: 1)
        await server.refuseUploads(422, #"{"error":"invalid_game","reason":"round"}"#)

        let report = await phone.sync.sync(.saved)
        await server.acceptUploads()
        let again = await phone.restarted().sync.sync(.appOpened)

        XCTAssertEqual(report.status, SyncStatus(waiting: 1, refused: 1))
        XCTAssertEqual(again.status, SyncStatus(waiting: 1, refused: 1))
        var uploads = await server.uploads
        XCTAssertEqual(uploads.count, 1)
        try await phone.addRound(game.id)
        let changed = await phone.sync.sync(.saved)
        XCTAssertEqual(changed.status, SyncStatus(waiting: 0))
        uploads = await server.uploads
        XCTAssertEqual(uploads.count, 2)
    }

    func testAServerFaultForOneGameDoesNotStopTheOthers() async throws {
        let server = FakeServer()
        let phone = Phone(server)
        let first = try await phone.startGame(rounds: 1)
        let second = try await phone.startGame(rounds: 1)
        await server.fail(game: second.id)

        let report = await phone.sync.sync(.saved)

        XCTAssertEqual(report.status, SyncStatus(waiting: 1, hold: .serverFault))
        let current = await server.current(first.id)
        XCTAssertEqual(current, first)
    }

    func testAnUploadCarriesTheDeviceIDWhichStaysTheSame() async throws {
        let server = FakeServer()
        let phone = Phone(server)
        let game = try await phone.startGame(rounds: 1)
        _ = await phone.sync.sync(.saved)
        let reopened = phone.restarted()
        try await reopened.addRound(game.id)
        _ = await reopened.sync.sync(.saved)

        let devices = await server.versions.map(\.deviceID)
        XCTAssertEqual(devices.count, 2)
        XCTAssertEqual(Set(devices).count, 1)
        XCTAssertNotEqual(try Phone(server).device.id(), devices[0])
        let request = await server.uploads[0]
        XCTAssertEqual(request.headers["Authorization"], "Bearer session-1")
        XCTAssertEqual(request.headers["Content-Type"], "application/json")
        XCTAssertEqual(
            request.url.absoluteString,
            "https://api.example.com/v1/games/\(game.id.uuidString.lowercased())")
    }

    func testEveryChangeRaisesTheEditCounter() async throws {
        let phone = Phone(FakeServer())
        var game = try await phone.startGame()
        var counters = [try await phone.file(game.id).editCounter]
        let changes: [(inout Game) throws -> Void] = [
            { try $0.add(roundOf($0)) },
            { try $0.correct(Round(id: $0.rounds[0].id, hearts: [$0.players[3]: 13], queenHolder: $0.players[0])) },
            { try $0.pause() },
            { try $0.resume() },
            { try $0.end(countingResult: true) },
        ]
        for change in changes {
            game = try await phone.change(game.id, change)
            counters.append(try await phone.file(game.id).editCounter)
        }

        XCTAssertEqual(counters, Array(1...6))
    }

    func testANameWithAnAtSignIsRefused() {
        var roster = PlayerRoster()

        XCTAssertThrowsError(try roster.add(name: "ann@home")) {
            XCTAssertEqual($0 as? PlayerError, .nameHasAtSign)
        }
        XCTAssertTrue(roster.players.isEmpty)
    }

    func testTheStatusLineSaysWhyGamesWait() {
        XCTAssertNil(SyncStatus(waiting: 0, hold: .signedOut).line)
        XCTAssertEqual(SyncStatus(waiting: 1).line, "1 game waiting to upload")
        XCTAssertEqual(
            SyncStatus(waiting: 2, hold: .signedOut).line, "2 games waiting to upload. Sign in to upload.")
        XCTAssertEqual(
            SyncStatus(waiting: 2, hold: .blocked).line,
            "2 games waiting to upload. This account is blocked.")
        XCTAssertEqual(
            SyncStatus(waiting: 1, hold: .limited(until: Date())).line,
            "1 game waiting to upload. Upload limit reached, the app tries again later.")
        XCTAssertEqual(
            SyncStatus(waiting: 1, hold: .unreachable).line, "1 game waiting to upload. No connection.")
        XCTAssertEqual(
            SyncStatus(waiting: 1, hold: .serverFault).line,
            "1 game waiting to upload. The server has a fault.")
        XCTAssertEqual(
            SyncStatus(waiting: 2, refused: 1).line,
            "2 games waiting to upload. The server refused 1.")
    }

    func testOnlyTheControllingPhoneScoresAndAPausedCopyCanBeResumed() {
        let mine = ScoringAccess(controlsGame: true, status: .active)
        XCTAssertTrue(mine.canScore && mine.canCorrect && mine.canResume)
        let live = ScoringAccess(controlsGame: false, status: .active)
        XCTAssertFalse(live.canScore || live.canCorrect || live.canResume)
        let paused = ScoringAccess(controlsGame: false, status: .paused)
        XCTAssertTrue(paused.canResume)
        XCTAssertFalse(paused.canScore || paused.canCorrect)
    }
}

/// Files that earlier builds wrote, with invented players. New builds must keep loading them.
final class OldFileTests: XCTestCase {
    private let gameID = UUID(uuidString: "11111111-2222-3333-4444-555555555555")!

    private let oldGame = """
        {"confirmedEdit":0,"controlsGame":true,"editCounter":3,"game":{"id":"11111111-2222-3333-4444-555555555555",\
        "players":["p1","p2","p3","p4"],"rounds":[{"hearts":{"p1":6,"p2":7},"id":"AAAAAAAA-2222-3333-4444-555555555555",\
        "queenHolder":"p3"}],"rules":{"target":100},"startedAt":"2026-12-01T19:00:00Z","status":"paused",\
        "updatedAt":"2026-12-01T19:30:00Z"},"schemaVersion":1,"scorerNumber":0}
        """
    private let oldPlayers = """
        {"roster":{"players":[{"id":"p1","isRegular":true,"name":"Ann"},{"id":"p2","isRegular":true,"name":"Ben"},\
        {"id":"p3","isRegular":false,"name":"Cat@club"},{"id":"p4","isRegular":true,"name":"Dan"}]},"schemaVersion":1}
        """

    func testFilesOfEarlierBuildsLoadAndUpload() async throws {
        let server = FakeServer()
        let phone = Phone(server)
        try FileManager.default.createDirectory(
            at: phone.folder.appendingPathComponent("Games"), withIntermediateDirectories: true)
        try Data(oldGame.utf8).write(to: phone.games.fileURL(for: gameID))
        try Data(oldPlayers.utf8).write(to: phone.players.url)

        let library = try await phone.games.loadAll()
        let roster = try await phone.players.load()

        XCTAssertEqual(library.unreadable, [])
        XCTAssertEqual(library.files.map(\.game.id), [gameID])
        XCTAssertEqual(library.unsent.count, 1)
        XCTAssertEqual(roster.players.map(\.name), ["Ann", "Ben", "Cat@club", "Dan"])

        let report = await phone.sync.sync(.appOpened)

        XCTAssertEqual(report.status, SyncStatus(waiting: 0))
        let current = await server.current(gameID)
        XCTAssertEqual(current, library.files[0].game)
        // Names are public: nothing after an "@" leaves the phone. The phone keeps its own name.
        let sent = await server.players["p3"]
        XCTAssertEqual(sent?.name, "Cat")
        let kept = try await phone.players.load()
        XCTAssertEqual(kept, roster)
    }
}
