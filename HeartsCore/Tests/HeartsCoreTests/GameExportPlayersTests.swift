import Foundation
import HeartsCore
import Testing

private func emptyDirectory() -> URL {
    FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
}

private func readBack(_ export: GameExport) throws -> GameExport {
    try GameExportCoder().decode(GameExportCoder().encode(export))
}

@Test func theNamesOfAllPlayersAreReadBackAlsoOfARemovedPlayer() async throws {
    let directory = emptyDirectory()
    let games = GameStore(directory: directory.appendingPathComponent("Games"))
    let players = PlayerStore(url: directory.appendingPathComponent("players.json"))
    var roster = PlayerRoster()
    let seated = try (1...4).map { try roster.add(name: "Player \($0)").id }
    let game = try Game(players: seated, at: start)
    try await games.save(game)
    roster.retire(seated[0])
    try await players.save(roster)

    let export = await GameExport(
        unsentFrom: try await games.loadAll(), playerStore: players, at: start)
    let restored = try readBack(export)

    #expect(restored == export)
    #expect(restored.players == roster.players)
    #expect(restored.players?.first { $0.id == seated[0] }?.name == "Player 1")
    #expect(restored.players?.first { $0.id == seated[0] }?.isRegular == false)
    #expect(restored.unreadable.isEmpty)
}

@Test func aPlayerFileThatCannotBeReadIsKeptAsItsBytes() async throws {
    let directory = emptyDirectory()
    let url = directory.appendingPathComponent("players.json")
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    let content = Data("{\"schemaVersion\":2}".utf8)
    try content.write(to: url)
    let games = GameStore(directory: directory.appendingPathComponent("Games"))

    let export = await GameExport(
        unsentFrom: try await games.loadAll(), playerStore: PlayerStore(url: url), at: start)
    let restored = try readBack(export)

    #expect(restored.players == nil)
    #expect(restored.unreadable.map(\.name) == ["players.json"])
    #expect(restored.unreadable.map(\.contents) == [content])
}

@Test func anExportWithoutPlayerRecordsCanStillBeRead() throws {
    let old = """
        {"exportedAt":"1970-01-01T00:16:40Z","formatVersion":1,"games":[],"unreadable":[]}
        """

    #expect(try GameExportCoder().decode(Data(old.utf8)).players == nil)
}
