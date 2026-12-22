import Foundation
import HeartsCore
import Testing

private func emptyFile() -> URL {
    FileManager.default.temporaryDirectory
        .appendingPathComponent(UUID().uuidString)
        .appendingPathComponent("players.json")
}

@Test func addedPlayersAreStillThereAfterARestart() async throws {
    let url = emptyFile()
    var roster = try await PlayerStore(url: url).load()
    let added = try roster.add(name: "  Player A ")
    try await PlayerStore(url: url).save(roster)

    let loaded = try await PlayerStore(url: url).load()

    #expect(loaded.regulars == [added])
    #expect(loaded.name(of: added.id) == "Player A")
}

@Test func namesAreLimited() throws {
    var roster = PlayerRoster()
    try roster.add(name: "Player A")

    #expect(throws: PlayerError.emptyName) { try roster.add(name: "   ") }
    #expect(throws: PlayerError.nameTooLong) {
        try roster.add(name: String(repeating: "x", count: PlayerRoster.maximumNameLength + 1))
    }
    #expect(throws: PlayerError.duplicateName) { try roster.add(name: "player a") }
}

@Test func thereAreAtMostTenRegularsAndARemovedPlayerKeepsTheName() throws {
    var roster = PlayerRoster()
    for number in 1...10 { try roster.add(name: "Player \(number)") }
    #expect(throws: PlayerError.tooManyRegulars) { try roster.add(name: "Player 11") }

    let first = roster.regulars[0]
    roster.retire(first.id)
    try roster.add(name: "Player 11")

    #expect(roster.regulars.count == 10)
    #expect(roster.name(of: first.id) == first.name)
    roster.retire(roster.regulars[0].id)
    #expect(try roster.add(name: first.name).id == first.id)
}

@Test func anUnreadablePlayerFileIsReportedAndNeverReplaced() async throws {
    let url = emptyFile()
    try FileManager.default.createDirectory(
        at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
    let content = Data("not players".utf8)
    try content.write(to: url)
    let store = PlayerStore(url: url)

    await #expect(throws: GameFileProblem.damaged) { try await store.load() }
    await #expect(throws: GameFileProblem.damaged) { try await store.save(PlayerRoster()) }
    #expect(try Data(contentsOf: url) == content)
}
