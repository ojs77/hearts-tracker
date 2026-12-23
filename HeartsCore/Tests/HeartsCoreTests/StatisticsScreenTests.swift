import Foundation
import HeartsCore
import Testing

private let day = 86_400.0

/// The same games on every run: a simple generator with a fixed seed.
private func generatedGames(_ count: Int, players: Int = 10) throws -> [Game] {
    var state: UInt64 = 42
    func next(_ limit: Int) -> Int {
        state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
        return Int((state >> 33) % UInt64(limit))
    }
    let everyone = (1...players).map { PlayerID("player-\($0)") }
    return try (0..<count).map { number in
        let first = next(players)
        let table = (0..<(4 + next(3))).map { everyone[(first + $0) % players] }
        let time = Date(timeIntervalSince1970: Double(number) * day)
        var game = try Game(players: table, at: time)
        while game.status == .active {
            var hearts: [PlayerID: Int] = [:]
            for _ in 0..<13 { hearts[table[next(table.count)], default: 0] += 1 }
            try game.add(Round(hearts: hearts, queenHolder: table[next(table.count)]), at: time)
        }
        return game
    }
}

@Test func theReportOfFiveHundredGamesIsReadyOffTheMainActorWithNoVisibleDelay() async throws {
    let games = try generatedGames(500)
    let calculator = StatisticsCalculator()
    var report: StatisticsReport?

    let time = await ContinuousClock().measure {
        report = await calculator.report(games: games, filter: StatisticsFilter())
    }

    // A debug build in the test container. A release build on a phone is faster.
    print("Report of 500 games: \(time)")
    #expect(time < .seconds(1))
    let expected = Statistics(games: games)
    #expect(report?.leaderboard == expected.leaderboard)
    #expect(report?.leaderboard.count == 10)
    let player = try #require(expected.leaderboard.first?.record.player)
    #expect(report?.player(player) == expected.player(player))
}

@Test func theLeaderboardSortsByEachHeadingAndKeepsProvisionalPlayersLast() throws {
    let entries = Statistics(games: try generatedGames(12)).leaderboard
    let settled = entries.filter { !$0.record.isProvisional }
    #expect(settled.count > 2)
    func name(_ id: PlayerID) -> String { id.rawValue }

    func players(_ column: LeaderboardColumn) -> [PlayerID] {
        column.sorted(entries, name: name).map(\.record.player)
    }

    for column in LeaderboardColumn.allCases {
        let provisional = column.sorted(entries, name: name).map(\.record.isProvisional)
        #expect(provisional == provisional.sorted { !$0 && $1 })
    }
    let count = settled.count
    #expect(players(.rating) == entries.map(\.record.player))
    #expect(
        Array(players(.games).prefix(count))
            == settled.sorted { $0.record.games > $1.record.games }.map(\.record.player))
    #expect(
        Array(players(.wins).prefix(count))
            == settled.sorted { $0.record.winRate > $1.record.winRate }.map(\.record.player))
    #expect(
        Array(players(.finish).prefix(count))
            == settled.sorted { $0.record.averagePlace < $1.record.averagePlace }.map(\.record.player))
    #expect(
        Array(players(.player).prefix(count))
            == settled.map(\.record.player).sorted { $0.rawValue < $1.rawValue })
}

@Test func theSelectionOnTheScreenBecomesAFilter() throws {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = try #require(TimeZone(identifier: "UTC"))
    let now = Date(timeIntervalSince1970: 400 * day)
    func filter(_ selection: StatisticsSelection) -> StatisticsFilter {
        selection.filter(now: now, calendar: calendar)
    }

    #expect(!StatisticsSelection().isFiltering)
    #expect(filter(StatisticsSelection()) == StatisticsFilter())
    #expect(StatisticsSelection(playerCount: 5).isFiltering)
    #expect(filter(StatisticsSelection(playerCount: 5)) == StatisticsFilter(playerCount: 5))
    #expect(
        filter(StatisticsSelection(range: .last30Days))
            == StatisticsFilter(from: Date(timeIntervalSince1970: 370 * day)))
    #expect(
        filter(StatisticsSelection(range: .last12Months)).from
            == calendar.date(byAdding: .month, value: -12, to: now))
    #expect(StatisticsSelection(range: .last3Months).isFiltering)
}

@Test func theChartScaleHasRoundNumbersAroundTheValues() {
    let form = ChartScale(fitting: [100, 94, 114])
    #expect(form.ticks == [90, 100, 110, 120])
    #expect(form.fraction(of: 90) == 0)
    #expect(form.fraction(of: 120) == 1)

    #expect(ChartScale(fitting: [0, 100]).ticks == [0, 25, 50, 75, 100])
    // A very short game can give an extreme score, also below zero.
    #expect(ChartScale(fitting: [-57, 130]).ticks == [-100, 0, 100, 200])
    // Equal values still make a scale.
    #expect(ChartScale(fitting: [100]).ticks == [90, 100, 110])
}

@Test func theLabelsAtTheEndOfTheLinesDoNotOverlap() {
    func spread(_ wanted: [Double]) -> [Double] {
        LabelSpread.positions(wanted, gap: 16, within: 0...100)
    }

    #expect(spread([10, 50, 90]) == [10, 50, 90])
    // The result keeps the order of the input.
    #expect(spread([52, 10, 50]) == [66, 10, 50])
    #expect(spread([95, 98, 100]) == [68, 84, 100])
    #expect(spread([]) == [])
}
