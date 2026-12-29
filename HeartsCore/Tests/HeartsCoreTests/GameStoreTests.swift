import Foundation
import Testing
import HeartsCore

private func emptyDirectory() -> URL {
    FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
}

private struct Stopped: Error {}

@Test func severalPausedGamesAreKeptAndAnyOneCanBeResumed() async throws {
    let directory = emptyDirectory()
    let store = GameStore(directory: directory)
    var first = try newGame()
    try first.add(round([13, 0, 0, 0], queen: 1), at: start)
    try first.pause(at: start)
    var second = try newGame(players: 6, target: 50)
    try second.pause(at: start)
    try await store.save(first)
    try await store.save(second)

    // A new store stands for an app that was started again.
    let reopened = GameStore(directory: directory)
    let library = try await reopened.loadAll()
    #expect(Set(library.files.map(\.game.id)) == [first.id, second.id])

    var resumed = try await reopened.load(first.id).game
    #expect(resumed == first)
    try resumed.resume(at: start)
    try await reopened.save(resumed)

    #expect(try await reopened.load(first.id).game.status == .active)
    #expect(try await reopened.load(second.id).game == second)
}

@Test func everySaveIncreasesTheEditCounterAndTheGameWaitsForUpload() async throws {
    let store = GameStore(directory: emptyDirectory())
    let game = try newGame()

    try await withThrowingTaskGroup(of: Void.self) { group in
        for _ in 1...20 { group.addTask { try await store.save(game) } }
        try await group.waitForAll()
    }

    let file = try await store.load(game.id)
    #expect(file.editCounter == 20)
    #expect(file.confirmedEdit == 0)
    #expect(file.scorerNumber == 0)
    #expect(file.controlsGame)
    #expect(file.isWaitingForUpload)
}

@Test func aSaveKeepsTheSyncFieldsThatAreInTheFile() async throws {
    let store = GameStore(directory: emptyDirectory())
    let game = try newGame()
    try await store.save(game)
    let url = store.fileURL(for: game.id)
    var document = try #require(
        try JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any])
    #expect(document["schemaVersion"] as? Int == 1)
    document["controlsGame"] = false
    document["scorerNumber"] = 3
    document["editCounter"] = 8
    document["confirmedEdit"] = 8
    try JSONSerialization.data(withJSONObject: document).write(to: url)
    #expect(try await store.load(game.id).isWaitingForUpload == false)

    let saved = try await store.save(game)

    #expect(saved.controlsGame == false)
    #expect(saved.scorerNumber == 3)
    #expect(saved.editCounter == 9)
    #expect(saved.confirmedEdit == 8)
}

@Test func aStopDuringASaveKeepsThePreviousVersion() async throws {
    let directory = emptyDirectory()
    var game = try newGame()
    try await GameStore(directory: directory).save(game)
    let saved = game
    try game.add(round([13, 0, 0, 0], queen: 1), at: start)

    // Stops after the new data is on disk and before it replaces the game file.
    let stopping = GameStore(
        directory: directory, writer: AtomicFileWriter(beforeReplace: { throw Stopped() }))
    await #expect(throws: Stopped.self) { try await stopping.save(game) }

    let restarted = GameStore(directory: directory)
    let library = try await restarted.loadAll()
    #expect(library.files.map(\.game) == [saved])
    #expect(library.unreadable.isEmpty)
    try await restarted.save(game)
    #expect(try await restarted.load(game.id).game == game)
}

@Test(arguments: [
    "",
    "{\"schemaVersion\":1,\"game\"",
    "not a game",
])
func anUnreadableFileIsReportedAndNeverReplaced(content: String) async throws {
    let directory = emptyDirectory()
    let store = GameStore(directory: directory)
    let damaged = try newGame()
    let good = try newGame()
    try await store.save(damaged)
    try await store.save(good)
    let url = store.fileURL(for: damaged.id)
    try Data(content.utf8).write(to: url)

    let library = try await store.loadAll()

    #expect(library.files.map(\.game.id) == [good.id])
    #expect(library.unreadable.map(\.url.lastPathComponent) == [url.lastPathComponent])
    #expect(library.unreadable.map(\.problem) == [.damaged])
    await #expect(throws: GameFileProblem.damaged) { try await store.save(damaged) }
    #expect(try Data(contentsOf: url) == Data(content.utf8))
}

@Test func aFileThatBreaksTheRulesIsUnreadable() async throws {
    let store = GameStore(directory: emptyDirectory())
    let game = try newGame()
    try await store.save(game)
    let url = store.fileURL(for: game.id)
    let text = try String(contentsOf: url, encoding: .utf8)
    try Data(text.replacingOccurrences(of: "\"player-4\"", with: "\"player-3\"").utf8).write(to: url)

    let library = try await store.loadAll()

    #expect(library.files.isEmpty)
    #expect(library.unreadable.map(\.problem) == [.damaged])
}

@Test func aFileFromANewerSchemaIsNeverSavedOver() async throws {
    let store = GameStore(directory: emptyDirectory())
    let game = try newGame()
    try await store.save(game)
    let url = store.fileURL(for: game.id)
    let newer = Data("{\"schemaVersion\":2,\"somethingNew\":true}".utf8)
    try newer.write(to: url)

    await #expect(throws: GameFileProblem.newerSchema(2)) { try await store.save(game) }

    #expect(try Data(contentsOf: url) == newer)
    #expect(try await store.loadAll().unreadable.map(\.problem) == [.newerSchema(2)])
}
