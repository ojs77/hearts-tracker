import HeartsCore
import SwiftUI

/// The chart and every round of a game. A tap on a round corrects it. A game in play can be ended early here.
struct RoundsView: View {
    let gameID: Game.ID
    @Environment(Scorebook.self) private var scorebook
    @Environment(Navigator.self) private var navigator
    @State private var isEnding = false

    var body: some View {
        if let game = scorebook.game(gameID) {
            screen(for: game)
        }
    }

    private func screen(for game: Game) -> some View {
        VStack(spacing: 0) {
            if game.rounds.isEmpty {
                Text("No rounds yet")
                    .foregroundStyle(.secondary)
                    .frame(maxHeight: .infinity)
            } else {
                chartAndRounds(of: game)
            }
            if game.needsEndDecision && scorebook.access(to: game).canCorrect {
                BottomPanel { EndDecisionPanel(game: game) }
            } else if game.status.isOpen && scorebook.access(to: game).canScore {
                BottomPanel { endEarlyButton(for: game) }
            }
        }
        .frame(maxWidth: .infinity)
        .background(Theme.background)
        .navigationTitle("Rounds")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func chartAndRounds(of game: Game) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                RunningTotalsCard(game: game)
                RoundTable(game: game)
                Text("Bold shows who took the Queen of Spades.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
        }
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
    }
    private func endEarlyButton(for game: Game) -> some View {
        Button("End game early") { isEnding = true }
            .buttonStyle(.wideQuiet)
            .confirmationDialog("End game early", isPresented: $isEnding, titleVisibility: .visible) {
                if !game.rounds.isEmpty {
                    Button("Count the result") { end(game, countingResult: true) }
                }
                Button("No result", role: .destructive) { end(game, countingResult: false) }
            } message: {
                Text("A game with no result stays in the list and is not in the statistics.")
            }
    }

    private func end(_ game: Game, countingResult: Bool) {
        if scorebook.change(game.id, { try $0.end(countingResult: countingResult) }) {
            navigator.path.removeLast()
        }
    }
}
