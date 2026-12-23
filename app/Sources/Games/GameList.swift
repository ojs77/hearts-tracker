import HeartsCore
import SwiftUI

/// The games on this phone: the active game, the paused games and the earlier games.
struct GameList: View {
    @Environment(Scorebook.self) private var scorebook
    @Environment(SyncModel.self) private var sync

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 20) {
                if !scorebook.fileProblems.isEmpty {
                    FileProblemsCard(problems: scorebook.fileProblems)
                }
                NoticedGames()
                ForEach(games(with: [.active])) { ActiveGameCard(game: $0) }
                section("Paused", games: games(with: [.paused])) { PausedGameRow(game: $0) }
                section("Finished", games: games(with: [.finished, .endedCounted, .endedNoResult])) {
                    EndedGameRow(game: $0)
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
        }
        .refreshable { await sync.run(.refresh) }
    }

    private func games(with statuses: [GameStatus]) -> [Game] {
        scorebook.games.filter { statuses.contains($0.status) }
    }

    @ViewBuilder
    private func section<Row: View>(
        _ title: String, games: [Game], @ViewBuilder row: @escaping (Game) -> Row
    ) -> some View {
        if !games.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                Text(title)
                    .font(.title3.bold())
                    .accessibilityAddTraits(.isHeader)
                LazyVStack(spacing: 0) {
                    ForEach(games) { game in
                        row(game)
                        if game.id != games.last?.id { Divider() }
                    }
                }
                .background(Theme.card, in: RoundedRectangle(cornerRadius: 14))
            }
        }
    }
}

private struct ActiveGameCard: View {
    let game: Game
    @Environment(Scorebook.self) private var scorebook
    @Environment(Navigator.self) private var navigator

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.title3.bold())
                Text("Playing to \(game.rules.target)")
                    .font(.footnote)
            }
            TotalsGrid(
                entries: game.players.map { (scorebook.name(of: $0), game.totals[$0, default: 0]) })
            if !scorebook.access(to: game).canScore {
                Text("Another phone scores this game.")
                    .font(.footnote)
            }
            Button(scorebook.access(to: game).canScore ? "Continue scoring" : "View game") {
                navigator.path = [.score(game.id)]
            }
                .buttonStyle(WideButtonStyle(fill: .white, ink: Theme.deepRed))
        }
        .foregroundStyle(.white)
        .padding(16)
        .background(Theme.deepRed, in: RoundedRectangle(cornerRadius: 16))
    }

    private var title: String {
        let round = "Round \(game.rounds.count + 1)"
        let leaders = game.leaders.map { scorebook.name(of: $0) }
        guard !leaders.isEmpty else { return round }
        return "\(round), \(leaders.formatted(.list(type: .and))) \(leaders.count == 1 ? "leads" : "lead")"
    }
}

private struct PausedGameRow: View {
    let game: Game
    @Environment(Scorebook.self) private var scorebook
    @Environment(Navigator.self) private var navigator

    var body: some View {
        TappableRow(label: "\(verb) \(scorebook.names(of: game))", action: { resume() }) {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(scorebook.names(of: game))
                    Text("Round \(game.rounds.count + 1), since \(date)")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Text(verb)
                    .foregroundStyle(Theme.accent)
                    .accessibilityHidden(true)
            }
        }
    }

    private var date: String {
        game.updatedAt.formatted(.dateTime.day().month(.wide))
    }

    /// A game of another phone opens first, so that a tap does not take it over.
    private var isMine: Bool { scorebook.access(to: game).canScore }
    private var verb: String { isMine ? "Resume" : "View" }

    private func resume() {
        if !isMine {
            navigator.path = [.score(game.id)]
        } else if scorebook.change(game.id, { try $0.resume() }) {
            navigator.path = [.score(game.id)]
        }
    }
}

private struct EndedGameRow: View {
    let game: Game
    @Environment(Scorebook.self) private var scorebook
    @Environment(Navigator.self) private var navigator

    var body: some View {
        TappableRow(label: title, identifier: title, action: { navigator.path = [.score(game.id)] }) {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(title)
                    Text("\(game.players.count) players, \(rounds)")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Text((game.endedAt ?? game.updatedAt).formatted(.dateTime.day().month(.abbreviated)))
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private var rounds: String {
        game.rounds.count == 1 ? "1 round" : "\(game.rounds.count) rounds"
    }

    private var title: String {
        if game.needsEndDecision { return "Reopen or count this game" }
        return scorebook.summary(of: game).pastHeadline ?? "No result"
    }
}

private struct FileProblemsCard: View {
    let problems: [FileProblem]

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(problems.count == 1 ? "1 file cannot be read" : "\(problems.count) files cannot be read")
                .font(.headline)
                .foregroundStyle(Theme.accent)
            ForEach(problems) { problem in
                VStack(alignment: .leading, spacing: 2) {
                    Text(problem.reason)
                    Text(problem.name)
                        .font(.caption.monospaced())
                        .foregroundStyle(.secondary)
                }
            }
            Text("The app keeps these files on this phone.")
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: 14))
    }
}
