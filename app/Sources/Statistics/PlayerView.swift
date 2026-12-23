import HeartsCore
import SwiftUI

/// The statistics of one player.
struct PlayerView: View {
    let player: PlayerID
    @Environment(Scorebook.self) private var scorebook
    @Environment(StatisticsModel.self) private var statistics

    var body: some View {
        let page = statistics.report?.player(player)
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                // The mockup has no filters here. They show when they change the figures.
                if statistics.selection.isFiltering {
                    FilterBar()
                }
                if let page {
                    FormCard(form: page.form)
                    FigureTiles(page: page)
                    HeadToHeadSection(opponents: page.headToHead)
                    PlayerGamesSection(page: page)
                } else if statistics.report != nil {
                    Text("No counted games")
                        .foregroundStyle(.secondary)
                }
                MergeSection(player: player)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
        }
        .background(Theme.background)
        .safeAreaInset(edge: .bottom, spacing: 0) { TabBar() }
        .navigationTitle(scorebook.name(of: player))
        .navigationBarTitleDisplayMode(.large)
        .toolbar {
            ToolbarItem(placement: .largeTitle) { header(rating: page?.record.rating) }
        }
    }

    private func header(rating: Double?) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(scorebook.name(of: player))
                .font(.largeTitle.bold())
            Spacer()
            if let rating {
                Text("Rating")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                Text(Figures.rating(rating))
                    .font(.largeTitle.bold())
            }
        }
        .lineLimit(1)
        .minimumScaleFactor(0.6)
        .frame(maxWidth: .infinity)
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
        .accessibilityElement(children: .combine)
    }
}
