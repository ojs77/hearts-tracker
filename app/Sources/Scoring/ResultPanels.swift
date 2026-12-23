import HeartsCore
import SwiftUI

/// The result of a game that is over, with "Share result".
struct ResultPanel: View {
    let game: Game
    @Environment(Scorebook.self) private var scorebook
    @Environment(Navigator.self) private var navigator

    var body: some View {
        let summary = scorebook.summary(of: game)
        VStack(alignment: .leading, spacing: 12) {
            Text(summary.headline ?? "Ended with no result")
                .font(.title2.bold())
            if summary.headline != nil {
                ShareLink(item: summary.shareText) { Text("Share result") }
                    .buttonStyle(.wide)
            }
            Button("New game, same players") {
                if let id = scorebook.startGame(players: game.players, target: game.rules.target) {
                    navigator.path = [.score(id)]
                }
            }
            .buttonStyle(.wideQuiet)
            if AppServices.history != nil && scorebook.isSettled(game.id) {
                Button("Correct or delete game") { navigator.path.append(.manage(game.id)) }
                    .frame(maxWidth: .infinity)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// An edit left a finished game without a player at the target. The scorer must choose.
struct EndDecisionPanel: View {
    let game: Game
    @Environment(Scorebook.self) private var scorebook

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("No player has reached \(game.rules.target) now.")
                .font(.headline)
            Button("Reopen the game") {
                scorebook.change(game.id) { try $0.reopen() }
            }
            .buttonStyle(.wide)
            Button("Count the result") {
                scorebook.change(game.id) { try $0.end(countingResult: true) }
            }
            .buttonStyle(.wideQuiet)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
