import HeartsCore
import SwiftUI

/// The six figures of a player.
struct FigureTiles: View {
    let page: PlayerStatistics
    @Environment(\.dynamicTypeSize) private var textSize

    var body: some View {
        let columns = textSize.isAccessibilitySize ? 2 : 3
        LazyVGrid(
            columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: columns), spacing: 8
        ) {
            tile("Games", "\(page.record.games)")
            tile("Wins", "\(page.record.wins)")
            tile("Average place", Figures.place(page.record.averagePlace))
            tile("Queen taken", Figures.percent(page.queenRate))
            tile("Moons shot", "\(page.moons)")
            tile("Clean rounds", Figures.percent(page.cleanRoundRate))
        }
    }

    private func tile(_ title: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.footnote)
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Text(value)
                .font(.title2.weight(.semibold))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: 14))
        .accessibilityElement(children: .combine)
    }
}

/// In how many of the shared games the player had the lower total.
struct HeadToHeadSection: View {
    let opponents: [HeadToHead]
    @Environment(Scorebook.self) private var scorebook

    var body: some View {
        StatisticsSection("Head to head") {
            ForEach(opponents, id: \.opponent) { record in
                HStack(spacing: 12) {
                    Text(scorebook.name(of: record.opponent))
                    Spacer()
                    Text("Ahead in \(record.ahead) of \(record.games) games")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 12)
                .accessibilityElement(children: .combine)
                if record.opponent != opponents.last?.opponent { Divider() }
            }
        }
    }
}

/// The best and worst games and the latest results. A tap opens the rounds of the game.
struct PlayerGamesSection: View {
    private static let recentGames = 10

    let page: PlayerStatistics

    var body: some View {
        StatisticsSection("Best and worst") {
            if let best = page.bestGame {
                PlayerGameRow(title: "Best game", result: best)
            }
            if let worst = page.worstGame {
                Divider()
                PlayerGameRow(title: "Worst game", result: worst)
            }
        }
        StatisticsSection("Recent results") {
            let recent = Array(page.results.prefix(Self.recentGames))
            ForEach(recent, id: \.gameID) { result in
                PlayerGameRow(
                    title: result.won ? "Won" : "Place \(result.place) of \(result.playerCount)",
                    result: result, showsPlace: false)
                if result.gameID != recent.last?.gameID { Divider() }
            }
        }
    }
}

private struct PlayerGameRow: View {
    let title: String
    let result: PlayerGameResult
    /// False when the title already says the place.
    var showsPlace = true
    @Environment(Navigator.self) private var navigator

    var body: some View {
        TappableRow(label: "Open game, \(title), \(date)", action: { navigator.showRounds(of: result.gameID) }) {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(title)
                    Text(details)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                }
                Spacer()
                Text(date)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private var details: String {
        let place = showsPlace ? "place \(result.place) of \(result.playerCount), " : ""
        return "\(result.total) points, \(place)rating \(Figures.rating(result.score))"
    }

    private var date: String {
        result.date.formatted(.dateTime.day().month(.abbreviated))
    }
}

/// A heading with a card below it.
struct StatisticsSection<Content: View>: View {
    private let title: String
    private let content: Content

    init(_ title: String, @ViewBuilder content: () -> Content) {
        self.title = title
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(.title3.bold())
                .accessibilityAddTraits(.isHeader)
            VStack(spacing: 0) { content }
                .background(Theme.card, in: RoundedRectangle(cornerRadius: 14))
        }
    }
}
