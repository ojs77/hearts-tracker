import Foundation
import HeartsCore
import Testing

private let a = seats[0]
private let b = seats[1]
private let c = seats[2]
private let d = seats[3]

private let day = 86_400.0

private func date(_ days: Int) -> Date {
    Date(timeIntervalSince1970: Double(days) * day)
}

/// A game with one round that is then counted. A takes 18 points, B 4, C 3 and D 1.
private func shortGame(day number: Int, players count: Int = 4) throws -> Game {
    var game = try Game(players: Array(seats.prefix(count)), at: date(number))
    try game.add(round([5, 4, 3, 1], queen: 0), at: date(number))
    try game.end(countingResult: true, at: date(number))
    return game
}

/// The round of `shortGame`, then a moon by B. Totals: A 44, B 4, C 29, D 27.
private func moonGame(day number: Int) throws -> Game {
    var game = try Game(players: Array(seats.prefix(4)), rules: GameRules(target: 20), at: date(number))
    try game.add(round([5, 4, 3, 1], queen: 0), at: date(number))
    try game.add(round([0, 13, 0, 0], queen: 1), at: date(number))
    return game
}

private func isClose(_ value: Double?, _ expected: Double) -> Bool {
    value.map { abs($0 - expected) < 0.001 } ?? false
}

private func record(_ player: PlayerID, in statistics: Statistics) -> PlayerRecord? {
    statistics.leaderboard.first { $0.record.player == player }?.record
}

// By hand, for 4 players: z = (round average - points) / 7.301677.
// Round [18, 4, 3, 1]: z = -1.574981, 0.342387, 0.479342, 0.753252.
// Moon by B: z = -2/3, 2, -2/3, -2/3.

@Test func theRatingsMatchTheHandCalculatedRounds() throws {
    let statistics = Statistics(games: [try moonGame(day: 1)])

    #expect(isClose(record(a, in: statistics)?.rating, 95.6891))
    #expect(isClose(record(b, in: statistics)?.rating, 104.5046))
    #expect(isClose(record(c, in: statistics)?.rating, 99.6398))
    #expect(isClose(record(d, in: statistics)?.rating, 100.1665))
}

@Test func aRoundOverTheLimitIsScaledAsAWhole() throws {
    // Points [0, 25, 1, 0]: B is at z = -2.53, so the round is scaled to
    // z = 26/37, -2, 22/37, 26/37. One round: rating = 100 + 100 z / 51.
    var game = try newGame()
    try game.add(round([0, 12, 1, 0], queen: 1), at: start)
    try game.end(countingResult: true, at: start)

    let statistics = Statistics(games: [game])

    #expect(isClose(record(a, in: statistics)?.rating, 101.3778))
    #expect(isClose(record(b, in: statistics)?.rating, 96.0784))
    #expect(isClose(record(c, in: statistics)?.rating, 101.1659))
}

@Test(arguments: [(4, -2.0 / 3), (5, -0.5), (6, -0.4)])
func aMoonGivesTheShooterTheMaximum(players: Int, others: Double) throws {
    var game = try newGame(players: players)
    try game.add(round([13, 0, 0, 0, 0, 0].prefix(players).map { $0 }, queen: 0), at: start)
    try game.end(countingResult: true, at: start)

    let statistics = Statistics(games: [game])

    #expect(isClose(record(a, in: statistics)?.rating, 100 + 200.0 / 51))
    #expect(isClose(record(b, in: statistics)?.rating, 100 + 100 * others / 51))
}

/// The same check as the simulation script `sim_e.py`, for every possible round.
@Test(arguments: [4, 5, 6])
func everyPossibleRoundStaysInTheLimitAndSumsToZero(players: Int) throws {
    func splits(_ total: Int, _ count: Int) -> [[Int]] {
        guard count > 1 else { return [[total]] }
        return (0...total).flatMap { first in splits(total - first, count - 1).map { [first] + $0 } }
    }
    var largest = 0.0
    var drift = 0.0
    for hearts in splits(13, players) {
        var game = try newGame(players: players)
        try game.add(round(hearts, queen: 0), at: start)
        try game.end(countingResult: true, at: start)
        let z = Statistics(games: [game]).leaderboard.map { ($0.record.rating - 100) * 51 / 100 }
        largest = max(largest, z.map(abs).max() ?? 0)
        drift = max(drift, abs(z.reduce(0, +)))
    }

    #expect(abs(largest - 2) < 1e-9)
    #expect(drift < 1e-9)
}

@Test func theLeaderboardRanksByRatingAndPutsProvisionalPlayersLast() throws {
    // A to D play five games. E plays one of them.
    let games = try (1...4).map { try moonGame(day: $0) } + [shortGame(day: 5, players: 5)]

    let board = Statistics(games: games).leaderboard

    #expect(board.map(\.record.player) == [b, d, c, a, seats[4]])
    #expect(board.map(\.rank) == [1, 2, 3, 4, nil])
    #expect(board.map(\.record.isProvisional) == [false, false, false, false, true])
    let best = try #require(board.first?.record)
    #expect(best.games == 5)
    #expect(best.wins == 4)
    #expect(isClose(best.winRate, 0.8))
    // Places: first four times, then fourth of five (E 0, D 1, C 3, B 4).
    #expect(isClose(best.averagePlace, 1.6))
}

@Test func equalLowestTotalsGiveEachPlayerAWinAndTheSamePlace() throws {
    var game = try newGame()
    try game.add(round([0, 0, 6, 7], queen: 2), at: start)
    try game.end(countingResult: true, at: start)

    let statistics = Statistics(games: [game])

    #expect(record(a, in: statistics)?.wins == 1)
    #expect(record(b, in: statistics)?.wins == 1)
    #expect(record(d, in: statistics)?.averagePlace == 3)
}

@Test func onlyGamesWithAResultCount() throws {
    var active = try newGame()
    try active.add(round([5, 4, 3, 1], queen: 0), at: start)
    var noResult = active
    try noResult.end(countingResult: false, at: start)
    var paused = try newGame()
    try paused.pause(at: start)
    // An edit can leave a finished game with no player at the target.
    var undecided = try newGame(target: 18)
    try undecided.add(round([5, 4, 3, 1], queen: 0), at: start)
    let first = undecided.rounds[0]
    try undecided.correct(Round(id: first.id, hearts: first.hearts, queenHolder: b), at: start)

    let statistics = Statistics(games: [active, noResult, paused, undecided])

    #expect(undecided.needsEndDecision)
    #expect(statistics.leaderboard.isEmpty)
    #expect(statistics.player(a) == nil)
}

@Test func theFiltersSelectGamesByDateAndNumberOfPlayers() throws {
    let games = [try shortGame(day: 1), try shortGame(day: 2, players: 5), try shortGame(day: 3)]
    func count(_ filter: StatisticsFilter) -> Int {
        Statistics(games: games, filter: filter).player(a)?.record.games ?? 0
    }

    #expect(count(StatisticsFilter()) == 3)
    #expect(count(StatisticsFilter(from: date(2))) == 2)
    #expect(count(StatisticsFilter(through: date(2))) == 2)
    #expect(count(StatisticsFilter(playerCount: 4)) == 2)
    #expect(count(StatisticsFilter(from: date(2), playerCount: 4)) == 1)
}

@Test func thePlayerPageShowsRatesAndResults() throws {
    let older = try shortGame(day: 1)
    let newer = try moonGame(day: 2)

    let page = try #require(Statistics(games: [newer, older]).player(b))

    // B took the Queen in 1 of 3 rounds (the moon) and had no clean round except the moon.
    #expect(isClose(page.queenRate, 1.0 / 3))
    #expect(page.moons == 1)
    #expect(isClose(page.cleanRoundRate, 1.0 / 3))
    #expect(page.results.map(\.gameID) == [newer.id, older.id])
    #expect(page.results.map(\.total) == [4, 4])
    #expect(page.results.map(\.place) == [1, 3])
    #expect(page.results.map(\.won) == [true, false])
    #expect(page.results.map(\.playerCount) == [4, 4])
    #expect(page.results.first?.date == date(2))
    #expect(page.bestGame?.gameID == newer.id)
    #expect(page.worstGame?.gameID == older.id)
}

@Test func theFormIsTheAverageOfTheLastTenGames() throws {
    // A game score is 100 + 100 x the average z of its rounds.
    // For A: short game -57.4981, moon game -12.0824.
    let games = try [moonGame(day: 1)] + (2...11).map { try shortGame(day: $0) }

    let form = try #require(Statistics(games: games).player(a)).form

    #expect(form.count == 11)
    #expect(form.map(\.date) == (1...11).map(date))
    #expect(isClose(form[0].value, -12.0824))
    #expect(isClose(form[1].value, -34.7903))
    #expect(isClose(form[10].value, -57.4981))
}

@Test func headToHeadCountsTheGamesThatBothPlayersPlayed() throws {
    var level = try Game(players: [a, b, c, d], at: date(3))
    try level.add(round([0, 0, 6, 7], queen: 2), at: date(3))
    try level.end(countingResult: true, at: date(3))
    let games = [try shortGame(day: 1), try shortGame(day: 2, players: 5), level]

    let statistics = Statistics(games: games)

    #expect(statistics.headToHead(b, against: a) == HeadToHead(opponent: a, games: 3, ahead: 2, behind: 0))
    #expect(statistics.headToHead(a, against: b).behind == 2)
    #expect(statistics.headToHead(a, against: b).level == 1)
    // Most shared games first. E played one game with A.
    #expect(statistics.player(a)?.headToHead.map(\.opponent) == [b, c, d, seats[4]])
}

@Test func theGamePageShowsRunningTotalsAndLeadChanges() throws {
    var game = try newGame()
    try game.add(round([5, 4, 3, 1], queen: 0), at: start)  // 18, 4, 3, 1: D leads
    try game.add(round([0, 0, 0, 13], queen: 2), at: start)  // 18, 4, 16, 14: B leads
    try game.add(round([0, 10, 3, 0], queen: 0), at: start)  // 31, 14, 19, 14: B and D
    try game.add(round([0, 0, 0, 13], queen: 3), at: start)  // moon by D: 57, 40, 45, 14
    let progress = GameProgress(game: game)

    #expect(progress.rounds.map(\.number) == [1, 2, 3, 4])
    #expect(progress.rounds.map { $0.totals[b] } == [4, 4, 14, 40])
    #expect(progress.rounds.map(\.leaders) == [[d], [b], [b, d], [d]])
    // A shared lead is not a change while one earlier leader still leads.
    #expect(progress.leadChanges == [LeadChange(round: 2, from: [d], to: [b])])
}
