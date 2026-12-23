#if DEBUG
    import Foundation
    import HeartsCore

    /// Invented data for UI tests and screenshots. It is not part of a release build.
    enum SampleData {
        private static let start = Date(timeIntervalSince1970: 1_796_000_000)
        private static let day: TimeInterval = 86_400

        static func writeIfRequested(to folder: DataFolder) async {
            guard let sample = UserDefaults.standard.string(forKey: "uiTestSample"),
                !FileManager.default.fileExists(atPath: folder.url.path)
            else { return }
            do {
                try await write(sample, to: folder)
            } catch {
                fatalError("The sample data cannot be written: \(error)")
            }
        }

        private static func write(_ sample: String, to folder: DataFolder) async throws {
            var roster = PlayerRoster()
            let letters = sample == "large" ? "ABCDEFGHIJ" : "ABCDEFGH"
            let players = try letters.map { try roster.add(name: "Player \($0)").id }
            try await PlayerStore(url: folder.players).save(roster)

            let games: [Game]
            switch sample {
            case "four": games = [try fourPlayerGame(players)]
            case "six": games = [try sixPlayerGame(players)]
            case "finished", "damaged": games = [try finishedGame(players)]
            case "history", "merged": games = try history(players)
            case "server": games = []
            case "statistics": games = try SampleSeason(players: players).forStatistics(before: start)
            case "large": games = try SampleSeason(players: players).large(before: start)
            default: games = []
            }
            let store = GameStore(directory: folder.games)
            for game in games { try await store.save(game) }
            // Players A and B played in one game, so the merge is marked.
            if sample == "merged" {
                roster.add(PlayerMerge(id: "sample", from: players[1], into: players[0]))
                try await PlayerStore(url: folder.players).save(roster)
            }
            // A finished game that is on the server, as a download leaves it.
            if sample == "server" {
                try await store.apply(download: finishedGame(players), version: 1)
            }
            // A game that another phone is scoring, as a download leaves it.
            if sample == "shared" {
                try await store.apply(download: fourPlayerGame(players), version: 1)
            }

            if sample == "damaged" {
                let url = store.fileURL(for: UUID())
                try Data("damaged".utf8).write(to: url)
            }
        }

        /// Totals 61, 28, 52 and 41 after seven rounds.
        private static func fourPlayerGame(_ players: [PlayerID]) throws -> Game {
            try game(
                Array(players.prefix(4)),
                hearts: [
                    [3, 2, 4, 4], [3, 2, 4, 4], [3, 2, 4, 4], [3, 2, 4, 4], [3, 2, 4, 4],
                    [3, 2, 3, 5], [4, 3, 3, 3],
                ],
                queens: [0, 0, 0, 1, 2, 2, 3], at: start)
        }

        /// Totals 41, 15, 52, 25, 30 and 19 after seven rounds.
        private static func sixPlayerGame(_ players: [PlayerID]) throws -> Game {
            try game(
                Array(players.prefix(6)),
                hearts: [
                    [2, 2, 2, 2, 2, 3], [2, 2, 2, 2, 2, 3], [2, 2, 2, 2, 2, 3],
                    [2, 2, 2, 2, 3, 2], [2, 2, 2, 1, 3, 3], [2, 3, 2, 1, 3, 2],
                    [3, 2, 1, 2, 2, 3],
                ],
                queens: [0, 0, 2, 2, 2, 3, 4], at: start)
        }

        /// Player A wins with 17. Player B reached the target of 30.
        private static func finishedGame(_ players: [PlayerID]) throws -> Game {
            try game(
                Array(players.prefix(4)), target: 30,
                hearts: [[13, 0, 0, 0], [4, 9, 0, 0]], queens: [0, 0], at: start - 9 * day)
        }

        private static func history(_ players: [PlayerID]) throws -> [Game] {
            func seats(_ indices: [Int]) -> [PlayerID] { indices.map { players[$0] } }
            var first = try game(
                seats([0, 4, 5, 6]), hearts: Array(repeating: [3, 3, 3, 4], count: 3),
                queens: [0, 1, 2], at: start - 10 * day)
            try first.pause(at: start - 10 * day)
            var second = try game(
                seats([1, 2, 3, 6, 7]), hearts: Array(repeating: [2, 2, 3, 3, 3], count: 8),
                queens: [0, 1, 2, 3, 4, 0, 1, 2], at: start - 23 * day)
            try second.pause(at: start - 23 * day)
            var shared = try game(
                seats([0, 1, 2, 3]), hearts: [[0, 0, 6, 7]], queens: [2], at: start - 12 * day)
            try shared.end(countingResult: true, at: start - 12 * day)
            return [
                try fourPlayerGame(players), first, second, try finishedGame(players), shared,
            ]
        }

        private static func game(
            _ players: [PlayerID], target: Int = GameRules.defaultTarget,
            hearts: [[Int]], queens: [Int], at time: Date
        ) throws -> Game {
            var game = try Game(players: players, rules: GameRules(target: target), at: time)
            for (counts, queen) in zip(hearts, queens) {
                let round = Round(
                    hearts: Dictionary(uniqueKeysWithValues: zip(players, counts)),
                    queenHolder: players[queen])
                try game.add(round, at: time)
            }
            return game
        }
    }
#endif
