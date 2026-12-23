import Foundation
import HeartsCore
import XCTest

/// Player merge and undo: games do not change, and a merged player counts once.
final class MergeTests: XCTestCase {
    private func history(_ phone: Phone) -> GameHistory {
        GameHistory(
            baseURL: URL(string: "https://api.example.com")!, transport: phone.server, tokens: phone.tokens,
            games: phone.games, device: phone.device)
    }

    private func finished(_ phone: Phone, _ names: [String]) async throws -> Game {
        let started = try await phone.startGame(names, rounds: 2)
        return try await phone.change(started.id) { try $0.end(countingResult: true) }
    }

    private func id(_ name: String, on phone: Phone) async throws -> PlayerID {
        let roster = try await phone.players.load()
        return try XCTUnwrap(roster.players.first { $0.name == name }).id
    }

    func testAMergeReachesAnotherPhoneAndCanBeUndone() async throws {
        let server = FakeServer()
        let phone = Phone(server)
        let other = Phone(server, token: "session-2")
        _ = try await finished(phone, ["Ann", "Ben", "Cat", "Dan"])
        _ = try await finished(phone, ["Annie", "Ben", "Cat", "Dan"])
        _ = await phone.sync.sync(.saved)
        let ann = try await id("Ann", on: phone)
        let annie = try await id("Annie", on: phone)

        let merge = try await history(phone).merge(annie, into: ann)
        var report = await other.sync.sync(.appOpened)

        XCTAssertEqual(report.changes.merges, [merge])
        var roster = try await other.players.load()
        XCTAssertEqual(roster.merges, [merge])
        XCTAssertFalse(roster.unmerged.contains { $0.id == annie })
        XCTAssertFalse(roster.regulars.contains { $0.id == annie })
        let games = try await other.games.loadAll().files.map(\.game)
        let merged = Statistics(games: games, merges: roster.merges)
        XCTAssertEqual(merged.player(ann)?.record.games, 2)
        XCTAssertNil(merged.player(annie))

        try await history(phone).undo(merge)
        report = await other.sync.sync(.refresh)

        roster = try await other.players.load()
        XCTAssertEqual(roster.merges, [])
        XCTAssertEqual(Statistics(games: games, merges: roster.merges).player(ann)?.record.games, 1)
    }

    func testAGameWithBothPlayersOfAMergeIsMarkedAndStillCounts() async throws {
        let server = FakeServer()
        let phone = Phone(server)
        let game = try await finished(phone, ["Ann", "Annie", "Cat", "Dan"])
        _ = await phone.sync.sync(.saved)
        let ann = try await id("Ann", on: phone)
        let annie = try await id("Annie", on: phone)
        let merge = try await history(phone).merge(annie, into: ann)
        _ = await phone.sync.sync(.refresh)
        let roster = try await phone.players.load()

        XCTAssertEqual(roster.conflict(in: game), merge)
        let statistics = Statistics(games: [game], merges: roster.merges)
        XCTAssertEqual(statistics.player(annie)?.record.games, 1)
        XCTAssertEqual(statistics.player(ann)?.record.games, 1)
    }

    func testAnEarlierMergeIsNotUndoneBeforeALaterOne() async throws {
        let server = FakeServer()
        let phone = Phone(server)
        _ = try await finished(phone, ["Ann", "Annie", "Nan", "Dan"])
        _ = await phone.sync.sync(.saved)
        let first = try await history(phone).merge(
            try await id("Nan", on: phone), into: try await id("Annie", on: phone))
        _ = try await history(phone).merge(
            try await id("Annie", on: phone), into: try await id("Ann", on: phone))

        do {
            try await history(phone).undo(first)
            XCTFail("no error")
        } catch {
            XCTAssertEqual(error as? HistoryError, .laterMerge)
        }
    }

    func testAChainOfMergesCountsAsTheLastPlayer() async throws {
        var roster = PlayerRoster()
        let ids = try ["Ann", "Annie", "Nan"].map { try roster.add(name: $0).id }
        roster.add(PlayerMerge(id: "1", from: ids[2], into: ids[1]))
        roster.add(PlayerMerge(id: "2", from: ids[1], into: ids[0]))

        XCTAssertEqual(roster.survivor(of: ids[2]), ids[0])
        XCTAssertEqual(roster.unmerged.map(\.id), [ids[0]])
    }
}
