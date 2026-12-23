import HeartsCore
import SwiftUI

/// The points of every round, newest first. A tap on a round corrects it.
/// Bold shows who took the Queen of Spades.
struct RoundTable: View {
    let game: Game
    @Environment(Scorebook.self) private var scorebook
    @Environment(Navigator.self) private var navigator
    @ScaledMetric private var numberWidth = 46.0

    var body: some View {
        LazyVStack(spacing: 0) {
            columns(Text("Round").foregroundStyle(.secondary)) { player in
                Text(scorebook.name(of: player))
                    .fontWeight(.semibold)
            }
            .font(.footnote)
            .frame(minHeight: 34)
            ForEach(Array(game.rounds.enumerated()).reversed(), id: \.element.id) { index, round in
                Theme.line.frame(height: 1)
                row(round, number: index + 1)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 4)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: 14))
    }

    private func row(_ round: Round, number: Int) -> some View {
        columns(Text("\(number)").foregroundStyle(.secondary)) { player in
            Text("\(round.points(for: player))")
                .fontWeight(round.queenHolder == player ? .bold : .regular)
        }
        .font(.subheadline.monospacedDigit())
        .frame(minHeight: 44)
        .overlay {
            // Only the controlling phone corrects a round. A copy shows the rounds.
            if scorebook.access(to: game).canCorrect {
                Button {
                    navigator.path.append(.editRound(game.id, round.id))
                } label: {
                    Color.clear.contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Edit round \(number)")
                .accessibilityValue(spoken(round))
                .accessibilityIdentifier("round-\(number)")
            }
        }
    }

    private func columns<Cell: View>(
        _ first: some View, @ViewBuilder player: @escaping (PlayerID) -> Cell
    ) -> some View {
        HStack(spacing: 4) {
            first.frame(width: numberWidth, alignment: .leading)
            ForEach(game.players, id: \.self) { id in
                player(id).frame(maxWidth: .infinity, alignment: .trailing)
            }
        }
        .lineLimit(1)
        .minimumScaleFactor(0.5)
    }

    private func spoken(_ round: Round) -> String {
        game.players.map { player in
            let queen = round.queenHolder == player ? ", Queen of Spades" : ""
            return "\(scorebook.name(of: player)) \(round.points(for: player))\(queen)"
        }
        .joined(separator: ". ")
    }
}
