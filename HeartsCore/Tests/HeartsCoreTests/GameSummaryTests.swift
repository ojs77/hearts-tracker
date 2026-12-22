import HeartsCore
import Testing

private func name(_ player: PlayerID) -> String {
    "Player " + ["A", "B", "C", "D"][seats.firstIndex(of: player)!]
}

@Test func theSharedTextGivesTheResultAndEveryTotalInOrder() throws {
    var game = try newGame(target: 20)
    try game.add(round([5, 4, 3, 1], queen: 0), at: start)
    try game.add(round([0, 13, 0, 0], queen: 1), at: start)

    let summary = GameSummary(game: game, name: name)

    #expect(summary.headline == "Player B wins with 4")
    #expect(summary.shareText == """
        Hearts: Player B wins with 4
        1. Player B 4
        2. Player D 27
        3. Player C 29
        4. Player A 44
        2 rounds, played to 20
        """)
}

@Test func equalLowestTotalsShareTheWinAndThePlace() throws {
    var game = try newGame()
    try game.add(round([0, 0, 6, 7], queen: 2), at: start)
    try game.end(countingResult: true, at: start)

    let summary = GameSummary(game: game, name: name)

    #expect(summary.headline == "Player A and Player B share the win with 0")
    #expect(summary.pastHeadline == "Player A and Player B shared the win")
    #expect(summary.shareText.contains("1. Player A 0\n1. Player B 0\n3. Player D 7\n4. Player C 19"))
}

@Test func theLeadersAreThePlayersWithTheLowestTotalAfterARound() throws {
    var game = try newGame()
    #expect(game.leaders.isEmpty)
    try game.add(round([0, 0, 6, 7], queen: 2), at: start)

    #expect(game.leaders == Array(seats.prefix(2)))
}
