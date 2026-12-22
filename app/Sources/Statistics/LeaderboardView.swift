import HeartsCore
import SwiftUI

struct LeaderboardView: View {
    @Environment(Navigator.self) private var navigator
    @Environment(StatisticsModel.self) private var statistics
    @State private var column = LeaderboardColumn.rating

    var body: some View {
        @Bindable var navigator = navigator
        NavigationStack(path: $navigator.leaderboardPath) {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    FilterBar()
                    if let report = statistics.report {
                        if report.leaderboard.isEmpty {
                            Text("No counted games")
                                .foregroundStyle(.secondary)
                        } else {
                            LeaderboardTable(entries: report.leaderboard, column: $column)
                            Text(
                                "100 is average and higher is better. Finish is the average place. "
                                    + "Tap a heading to sort by it."
                            )
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 16)
                .padding(.vertical, 8)
            }
            .background(Theme.background)
            .safeAreaInset(edge: .bottom, spacing: 0) { TabBar() }
            .navigationTitle("Leaderboard")
            .navigationDestination(for: PlayerID.self) { PlayerView(player: $0) }
        }
    }
}
