import HeartsCore
import SwiftUI

/// The period and the table size of the statistics.
struct FilterBar: View {
    @Environment(StatisticsModel.self) private var statistics

    var body: some View {
        @Bindable var statistics = statistics
        HStack(spacing: 8) {
            menu(statistics.selection.range.title, identifier: "filter-range") {
                Picker("Period", selection: $statistics.selection.range) {
                    ForEach(DateRange.allCases, id: \.self) { Text($0.title).tag($0) }
                }
            }
            menu(tableSize(statistics.selection.playerCount), identifier: "filter-players") {
                Picker("Table size", selection: $statistics.selection.playerCount) {
                    Text(tableSize(nil)).tag(Int?.none)
                    ForEach(Array(GameRules.allowedPlayers), id: \.self) {
                        Text(tableSize($0)).tag(Int?.some($0))
                    }
                }
            }
        }
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
    }

    private func tableSize(_ count: Int?) -> String {
        count.map { "\($0) players" } ?? "Any table size"
    }

    private func menu<Options: View>(
        _ title: String, identifier: String, @ViewBuilder options: () -> Options
    ) -> some View {
        Menu {
            options()
        } label: {
            HStack(spacing: 6) {
                Text(title)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                Image(systemName: "chevron.down")
                    .font(.caption.bold())
                    .foregroundStyle(.secondary)
                    .accessibilityHidden(true)
            }
            .font(.subheadline)
            .foregroundStyle(Color.primary)
            .padding(.horizontal, 14)
            .frame(minHeight: 44)
            .background(Theme.card, in: RoundedRectangle(cornerRadius: 12))
        }
        .accessibilityIdentifier(identifier)
    }
}

private extension DateRange {
    var title: String {
        switch self {
        case .allTime: "All time"
        case .last30Days: "Last 30 days"
        case .last3Months: "Last 3 months"
        case .last12Months: "Last 12 months"
        }
    }
}
