import HeartsCore
import SwiftUI

/// Each player with the points of the round that is being entered, and the total.
struct ScoreTable: View {
    let game: Game
    /// Nil when no round is being entered.
    let draft: RoundDraft?
    let select: (PlayerID) -> Void
    @Environment(Scorebook.self) private var scorebook
    @ScaledMetric private var pointsWidth = 64.0
    @ScaledMetric private var totalWidth = 48.0

    var body: some View {
        VStack(spacing: 0) {
            columns(
                Text("Playing to \(game.rules.target)"),
                Text("This round"),
                Text("Total")
            )
            .font(.caption)
            .foregroundStyle(.secondary)
            .padding(.vertical, 7)
            ForEach(game.players, id: \.self) { player in
                Divider().overlay(Theme.line)
                row(player)
            }
        }
        .background(Theme.card)
        .clipShape(RoundedRectangle(cornerRadius: 14))
    }

    private func columns(_ name: some View, _ points: some View, _ total: some View) -> some View {
        HStack(spacing: 8) {
            name.frame(maxWidth: .infinity, alignment: .leading)
            points.frame(width: pointsWidth, alignment: .trailing)
            total.frame(width: totalWidth, alignment: .trailing)
        }
        .lineLimit(1)
        .minimumScaleFactor(0.6)
        .padding(.horizontal, 14)
    }

    private func row(_ player: PlayerID) -> some View {
        let selected = draft?.selected == player
        let hasQueen = draft?.queenHolder == player
        let points = draft?.points(of: player)
        let total = game.totals[player, default: 0]
        let badge = self.badge(for: player)
        return Button {
            select(player)
        } label: {
            columns(
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(scorebook.name(of: player))
                        .fontWeight(selected ? .semibold : .regular)
                    if let badge {
                        Text(badge)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                },
                HStack(spacing: 4) {
                    if hasQueen {
                        Image(systemName: "suit.spade.fill").font(.footnote)
                    }
                    Text(points.map(String.init) ?? "–")
                }
                .font(.title3.weight(.semibold).monospacedDigit()),
                Text("\(total)")
                    .font(.title3.monospacedDigit())
                    .foregroundStyle(.secondary)
            )
            .frame(minHeight: 50)
            .background(selected ? Theme.tint : Theme.card)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .allowsHitTesting(draft != nil)
        .accessibilityLabel("Edit \(scorebook.name(of: player))")
        .accessibilityValue(spoken(points: points, total: total, hasQueen: hasQueen, badge: badge))
    }

    private func spoken(points: Int?, total: Int, hasQueen: Bool, badge: String?) -> String {
        var parts = ["This round \(points.map(String.init) ?? "none")", "total \(total)"]
        if hasQueen { parts.append("Queen of Spades") }
        if let badge { parts.append(badge.lowercased()) }
        return parts.joined(separator: ", ")
    }

    private func badge(for player: PlayerID) -> String? {
        if game.winners.contains(player) { return "Winner" }
        return game.status.isOpen && game.leaders.contains(player) ? "Leading" : nil
    }
}

extension GameStatus {
    /// The game can still take rounds, now or after a resume.
    var isOpen: Bool { self == .active || self == .paused }
}
