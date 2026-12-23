#if DEBUG
    import Foundation
    import HeartsCore

    /// Many invented games, the same on every run.
    struct SampleSeason {
        let players: [PlayerID]

        /// Forty weekly games. The last player joins for three of them, so is provisional.
        func forStatistics(before end: Date) throws -> [Game] {
            let regulars = Array(players.dropLast())
            var random = SampleRandom()
            return try (0..<40).map { number in
                var table = seats(from: regulars, game: number)
                if number >= 37 { table[1] = players[players.count - 1] }
                return try game(table, at: end - Double(40 - number) * 7 * 86_400, random: &random)
            }
        }

        /// Five hundred games, for the check of speed.
        func large(before end: Date) throws -> [Game] {
            var random = SampleRandom()
            return try (0..<500).map { number in
                try game(
                    seats(from: players, game: number), at: end - Double(500 - number) * 86_400,
                    random: &random)
            }
        }

        /// Four to six players. The first seat moves on each time.
        private func seats(from all: [PlayerID], game number: Int) -> [PlayerID] {
            (0..<(4 + number % 3)).map { all[(number / 3 + $0) % all.count] }
        }

        /// Plays until the target. Players later in the list take fewer hearts, so ratings differ.
        private func game(_ table: [PlayerID], at time: Date, random: inout SampleRandom) throws -> Game {
            let weights = table.map { player in
                let index = players.firstIndex(of: player) ?? 0
                return 10 + (index * 3) % players.count
            }
            func taker() -> PlayerID {
                var pick = random.next(weights.reduce(0, +))
                for (player, weight) in zip(table, weights) {
                    if pick < weight { return player }
                    pick -= weight
                }
                return table[0]
            }
            var game = try Game(players: table, at: time)
            while game.status == .active {
                var hearts: [PlayerID: Int] = [:]
                let moon = random.next(40) == 0 ? taker() : nil
                for _ in 0..<13 { hearts[moon ?? taker(), default: 0] += 1 }
                try game.add(Round(hearts: hearts, queenHolder: moon ?? taker()), at: time)
            }
            return game
        }
    }

    private struct SampleRandom {
        private var state: UInt64 = 7

        mutating func next(_ limit: Int) -> Int {
            state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
            return Int((state >> 33) % UInt64(limit))
        }
    }
#endif
