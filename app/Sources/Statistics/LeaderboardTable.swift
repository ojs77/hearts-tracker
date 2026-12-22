import HeartsCore
import SwiftUI

/// The players with their figures. A tap on a heading sorts, and a tap on a row opens the player.
struct LeaderboardTable: View {
    let entries: [LeaderboardEntry]
    @Binding var column: LeaderboardColumn
    @Environment(Scorebook.self) private var scorebook
    @Environment(Navigator.self) private var navigator
    @ScaledMetric private var rankWidth = 18.0
    @ScaledMetric private var ratingWidth = 58.0
    @ScaledMetric private var winsWidth = 50.0
    @ScaledMetric private var finishWidth = 50.0
    @ScaledMetric private var gamesWidth = 50.0

    var body: some View {
        LazyVStack(spacing: 0) {
            headings
            ForEach(column.sorted(entries) { scorebook.name(of: $0) }, id: \.record.player) { entry in
                Theme.line.frame(height: 1)
                row(entry)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 4)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: 14))
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
    }

    private var headings: some View {
        columns(
            heading("Player", .player, alignment: .leading),
            heading("Rating", .rating),
            heading("Wins", .wins),
            heading("Finish", .finish),
            heading("Games", .games))
    }

    private func heading(
        _ title: String, _ sort: LeaderboardColumn, alignment: Alignment = .trailing
    ) -> some View {
        let selected = column == sort
        return Button {
            column = sort
        } label: {
            Text(title)
                .font(.footnote.weight(selected ? .semibold : .regular))
                .foregroundStyle(selected ? Theme.accent : Color.secondary)
                .frame(maxWidth: .infinity, minHeight: 38, alignment: alignment)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("sort-\(title)")
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func row(_ entry: LeaderboardEntry) -> some View {
        let record = entry.record
        let name = scorebook.name(of: record.player)
        return columns(
            HStack(spacing: 10) {
                Text(entry.rank.map(String.init) ?? "")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .frame(width: rankWidth, alignment: .leading)
                VStack(alignment: .leading, spacing: 0) {
                    Text(name)
                    if record.isProvisional {
                        Text("Provisional")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
            },
            Text(Figures.rating(record.rating))
                .font(.title3.weight(.semibold))
                .foregroundStyle(record.isProvisional ? Color.secondary : Color.primary),
            Text(Figures.percent(record.winRate)),
            Text(Figures.place(record.averagePlace)),
            Text("\(record.games)")
        )
        .font(.subheadline.monospacedDigit())
        .frame(minHeight: 54)
        .overlay {
            Button {
                navigator.leaderboardPath.append(record.player)
            } label: {
                Color.clear.contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Open \(name)")
        }
    }

    private func columns(
        _ player: some View, _ rating: some View, _ wins: some View, _ finish: some View,
        _ games: some View
    ) -> some View {
        HStack(spacing: 0) {
            player.frame(maxWidth: .infinity, alignment: .leading)
            rating.frame(width: ratingWidth, alignment: .trailing)
            wins.frame(width: winsWidth, alignment: .trailing)
            finish.frame(width: finishWidth, alignment: .trailing)
            games.frame(width: gamesWidth, alignment: .trailing)
        }
        .lineLimit(1)
        .minimumScaleFactor(0.6)
    }
}
