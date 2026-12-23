import HeartsCore
import SwiftUI

/// The screen of the chosen tab. It also keeps the statistics up to date, so they are ready before
/// their tab is opened.
struct RootView: View {
    @Environment(Scorebook.self) private var scorebook
    @Environment(Navigator.self) private var navigator
    @Environment(StatisticsModel.self) private var statistics

    private struct Input: Equatable {
        let revision: Int
        let selection: StatisticsSelection
        let merges: [PlayerMerge]
    }

    var body: some View {
        // A `Group` would give the task to each screen and calculate again at every change of tab.
        ZStack {
            switch navigator.tab {
            case .games: GamesView()
            case .leaderboard: LeaderboardView()
            case .players: PlayersView()
            }
        }
        .task(
            id: Input(
                revision: scorebook.revision, selection: statistics.selection, merges: scorebook.roster.merges)
        ) {
            guard scorebook.isLoaded else { return }
            await statistics.refresh(games: scorebook.games, merges: scorebook.roster.merges)
        }
    }
}
