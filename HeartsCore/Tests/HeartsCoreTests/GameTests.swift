import Testing
import HeartsCore

@Test(arguments: [4, 5, 6])
func fourToSixPlayersCanPlayARound(count: Int) throws {
    var game = try newGame(players: count)
    var hearts = Array(repeating: 0, count: count)
    hearts[0] = 10
    hearts[count - 1] = 3

    try game.add(round(hearts, queen: 1), at: start)

    var expected = hearts
    expected[1] = 13
    #expect(totals(of: game) == expected)
}

@Test(arguments: [3, 7])
func threeAndSevenPlayersAreRefused(count: Int) {
    #expect(throws: GameError.playerCount) { try newGame(players: count) }
}

@Test func shootingTheMoonGivesEveryOtherPlayerTwentySix() throws {
    var game = try newGame()

    try game.add(round([0, 13, 0, 0], queen: 1), at: start)
    // All the hearts without the Queen is not a moon.
    try game.add(round([13, 0, 0, 0], queen: 2), at: start)

    #expect(totals(of: game) == [39, 0, 39, 26])
}

@Test func aRoundThatCannotHappenIsRefused() throws {
    var game = try newGame()

    #expect(throws: GameError.invalidRound) { try game.add(round([12, 0, 0, 0], queen: 0), at: start) }
    #expect(throws: GameError.invalidRound) { try game.add(round([14, -1, 0, 0], queen: 0), at: start) }
    #expect(throws: GameError.invalidRound) { try game.add(round([13, 0, 0, 0], queen: 5), at: start) }
    #expect(throws: GameError.invalidRound) { try game.add(round([8, 0, 0, 0, 5], queen: 0), at: start) }
    #expect(game.rounds.isEmpty)
}

@Test func theGameEndsAtTheChosenTargetAndEqualLowestTotalsShareTheWin() throws {
    var game = try newGame(target: 26)
    try game.add(round([0, 0, 7, 6], queen: 2), at: start)
    #expect(game.status == .active)
    #expect(game.winners.isEmpty)

    try game.add(round([0, 0, 7, 6], queen: 2), at: start)

    #expect(game.status == .finished)
    #expect(game.winners == [seats[0], seats[1]])
    #expect(throws: GameError.notAllowedNow) { try game.add(round([13, 0, 0, 0], queen: 1), at: start) }
}

@Test func anEditOfAnEarlierRoundChangesTheTotals() throws {
    var game = try newGame()
    let first = round([13, 0, 0, 0], queen: 1)
    try game.add(first, at: start)
    try game.add(round([0, 0, 13, 0], queen: 3), at: start)

    try game.correct(
        Round(id: first.id, hearts: [seats[3]: 13], queenHolder: seats[0]), at: start)

    #expect(totals(of: game) == [13, 0, 13, 26])
    #expect(game.rounds.count == 2)
}

@Test func anEditCanEndAGameAndCanLeaveAFinishedGameWaitingForADecision() throws {
    var game = try newGame(target: 26)
    let first = round([13, 0, 0, 0], queen: 1)
    try game.add(first, at: start)

    try game.correct(
        Round(id: first.id, hearts: [seats[0]: 13], queenHolder: seats[0]), at: start)
    #expect(game.status == .finished)

    try game.correct(
        Round(id: first.id, hearts: [seats[0]: 13], queenHolder: seats[1]), at: start)
    #expect(game.needsEndDecision)
    #expect(game.winners.isEmpty)

    try game.reopen(at: start)
    #expect(game.status == .active)
}

@Test func aGameEndedEarlyHasAWinnerOnlyWhenTheResultCounts() throws {
    var counted = try newGame()
    try counted.add(round([10, 3, 0, 0], queen: 0), at: start)
    var discarded = counted

    try counted.end(countingResult: true, at: start)
    try discarded.end(countingResult: false, at: start)

    #expect(counted.status == .endedCounted)
    #expect(counted.winners == [seats[2], seats[3]])
    #expect(discarded.status == .endedNoResult)
    #expect(discarded.winners.isEmpty)
}

@Test func thePlayersAreFixedAfterTheFirstRound() throws {
    var game = try newGame()
    try game.changePlayers(Array(seats.prefix(5)), at: start)
    #expect(game.players.count == 5)

    try game.add(round([13, 0, 0, 0, 0], queen: 1), at: start)

    #expect(throws: GameError.playersFixed) { try game.changePlayers(Array(seats.prefix(4)), at: start) }
}
