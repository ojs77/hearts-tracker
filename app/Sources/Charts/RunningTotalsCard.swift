import HeartsCore
import SwiftUI

/// The running totals of a game, and where the lead changed.
struct RunningTotalsCard: View {
    private static let colours: [Color] = [
        Color(red: 0.145, green: 0.490, blue: 0.878), Color(red: 0.957, green: 0.447, blue: 0.188),
        Color(red: 0.000, green: 0.722, blue: 0.580), Color(red: 0.949, green: 0.651, blue: 0.000),
        Color(red: 0.557, green: 0.357, blue: 0.851), Color(red: 0.839, green: 0.200, blue: 0.424),
    ]
    private static let longestName = 9

    let game: Game
    @Environment(Scorebook.self) private var scorebook

    var body: some View {
        let progress = GameProgress(game: game)
        ChartCard(title: "Running total, lowest wins") {
            LineChart(
                lines: lines(progress),
                scale: ChartScale(
                    fitting: [0, Double(game.rules.target), Double(game.totals.values.max() ?? 0)]),
                reference: LineChart.Reference(
                    value: Double(game.rules.target), label: "Ends at \(game.rules.target)"),
                stepLabels: roundNumbers
            )
            .frame(height: 172)
            .accessibilityElement()
            .accessibilityLabel(spoken)
            Text(leadChanges(progress))
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
    }

    /// Each line starts at zero, before the first round.
    private func lines(_ progress: GameProgress) -> [LineChart.Line] {
        game.players.enumerated().map { seat, player in
            var name = scorebook.name(of: player)
            if name.count > Self.longestName {
                name = String(name.prefix(Self.longestName - 1)) + "…"
            }
            return LineChart.Line(
                values: [0] + progress.rounds.map { Double($0.totals[player, default: 0]) },
                colour: Self.colours[seat % Self.colours.count],
                endLabel: "\(name) \(game.totals[player, default: 0])")
        }
    }

    private var roundNumbers: [(step: Int, label: String)] {
        let count = game.rounds.count
        guard count > 0 else { return [] }
        return stride(from: 1, through: count, by: max(1, (count + 3) / 4)).map { ($0, "\($0)") }
    }

    private func leadChanges(_ progress: GameProgress) -> String {
        let rounds = progress.leadChanges.map { "\($0.round)" }
        switch rounds.count {
        case 0: return "No lead changes"
        case 1: return "1 lead change, in round \(rounds[0])"
        default: return "\(rounds.count) lead changes, in rounds \(rounds.formatted(.list(type: .and)))"
        }
    }

    private var spoken: String {
        let totals = game.players.map { "\(scorebook.name(of: $0)) \(game.totals[$0, default: 0])" }
        return "Running totals after \(game.rounds.count) rounds. "
            + totals.joined(separator: ", ") + ". The game ends at \(game.rules.target)."
    }
}
