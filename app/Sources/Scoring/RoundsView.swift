import HeartsCore
import SwiftUI

/// Every round of a game. A tap on a round corrects it. A game in play can be ended early here.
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
            totals(of: game)
            if game.rounds.isEmpty {
                Text("No rounds yet")
                    .foregroundStyle(.secondary)
                    .frame(maxHeight: .infinity)
            } else {
                rounds(of: game)
            }
            if game.needsEndDecision {
                BottomPanel { EndDecisionPanel(game: game) }
            } else if game.status.isOpen {
                BottomPanel { endEarlyButton(for: game) }
            }
        }
        .background(Theme.background)
        .navigationTitle("Rounds")
        .navigationBarTitleDisplayMode(.inline)
    }

    /// The totals and the leader stay above the list of rounds.
    private func totals(of game: Game) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            if !game.leaders.isEmpty {
                let names = game.leaders.map { scorebook.name(of: $0) }.formatted(.list(type: .and))
                Text("\(game.status.isOpen ? "Leading" : "Lowest"): \(names)")
                    .font(.headline)
            }
            TotalsGrid(
                entries: game.players.map { (scorebook.name(of: $0), game.totals[$0, default: 0]) })
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: 14))
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
    }

    /// The newest round is first.
    private func rounds(of game: Game) -> some View {
        ScrollView {
            LazyVStack(spacing: 8) {
                ForEach(Array(game.rounds.enumerated()).reversed(), id: \.element.id) { index, round in
                    TappableRow(
                        label: "Edit round \(index + 1)", identifier: "round-\(index + 1)",
                        action: { navigator.path.append(.editRound(game.id, round.id)) }
                    ) {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("Round \(index + 1)")
                                .font(.headline)
                            Text(points(of: round, in: game))
                                .foregroundStyle(.secondary)
                        }
                    }
                    .background(Theme.card, in: RoundedRectangle(cornerRadius: 14))
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 8)
        }
    }

    private func points(of round: Round, in game: Game) -> String {
        game.players.map { player in
            let queen = round.queenHolder == player ? " ♠" : ""
            // Non-breaking spaces keep a name and its points on one line.
            return "\(scorebook.name(of: player)) \(round.points(for: player))\(queen)"
                .replacingOccurrences(of: " ", with: "\u{00A0}")
        }
        .joined(separator: " · ")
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
