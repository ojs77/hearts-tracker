import Foundation
import HeartsCore

/// Invented players. The repository is public, so no real names or game data.
let seats: [PlayerID] = (1...7).map { PlayerID("player-\($0)") }
let start = Date(timeIntervalSince1970: 1_000)

func newGame(players count: Int = 4, target: Int = GameRules.defaultTarget) throws -> Game {
    try Game(players: Array(seats.prefix(count)), rules: GameRules(target: target), at: start)
}

/// Hearts are listed by seat. `queen` is the seat of the player who took the Queen of Spades.
func round(_ hearts: [Int], queen: Int) -> Round {
    Round(
        hearts: Dictionary(uniqueKeysWithValues: zip(seats, hearts)),
        queenHolder: seats[queen])
}

func totals(of game: Game) -> [Int] {
    game.players.map { game.totals[$0] ?? -1 }
}
