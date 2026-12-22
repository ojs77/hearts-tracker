import Foundation
import Testing
import HeartsCore

private func emptyDirectory() -> URL {
    FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
}

@Test func anExportIsReadBackWithNoLoss() async throws {
    let store = GameStore(directory: emptyDirectory())
    var played = try newGame()
    try played.add(round([13, 0, 0, 0], queen: 0), at: start)
    try played.add(round([5, 8, 0, 0], queen: 2), at: start)
    try played.pause(at: start)
    var ended = try newGame(players: 6, target: 50)
    try ended.add(round([3, 2, 2, 2, 2, 2], queen: 5), at: start)
    try ended.end(countingResult: true, at: start)
    try await store.save(played)
    try await store.save(played)
    try await store.save(ended)
    let damaged = try newGame()
    try await store.save(damaged)
    let damagedBytes = Data([0x00, 0xFF, 0x7B, 0x22])
    try damagedBytes.write(to: store.fileURL(for: damaged.id))
    let library = try await store.loadAll()

    let export = GameExport(unsentFrom: library, at: start)
    let readBack = try GameExportCoder().decode(GameExportCoder().encode(export))

    #expect(readBack == export)
    #expect(readBack.exportedAt == start)
    #expect(Set(readBack.games.map(\.game.id)) == [played.id, ended.id])
    #expect(readBack.games.first { $0.game.id == played.id }?.game == played)
    #expect(readBack.games.first { $0.game.id == played.id }?.editCounter == 2)
    #expect(readBack.games.first { $0.game.id == ended.id }?.game == ended)
    #expect(readBack.unreadable.map(\.name) == [store.fileURL(for: damaged.id).lastPathComponent])
    #expect(readBack.unreadable.map(\.contents) == [damagedBytes])
}

@Test func onlyGamesThatAreNotUploadedAreExportedAndCounted() async throws {
    let store = GameStore(directory: emptyDirectory())
    let sent = try newGame()
    let unsent = try newGame()
    try await store.save(sent)
    try await store.save(unsent)
    // Stands for the server that confirms the first edit.
    let url = store.fileURL(for: sent.id)
    var document = try #require(
        try JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any])
    document["confirmedEdit"] = 1
    try JSONSerialization.data(withJSONObject: document).write(to: url)

    let library = try await store.loadAll()

    #expect(library.unsent.map(\.game.id) == [unsent.id])
    #expect(GameExport(unsentFrom: library, at: start).games.map(\.game.id) == [unsent.id])
}

@Test func anExportThatCannotBeReadInFullIsRefused() {
    #expect(throws: GameExportProblem.newerFormat(2)) {
        try GameExportCoder().decode(Data("{\"formatVersion\":2}".utf8))
    }
    #expect(throws: GameExportProblem.damaged) {
        try GameExportCoder().decode(Data("{\"formatVersion\":1,\"games\"".utf8))
    }
}
