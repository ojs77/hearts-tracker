import HeartsCore
import SwiftUI

/// What the person must know about one game: rounds that are kept apart, and a merge that the
/// game speaks against.
struct GameNotices: View {
    let game: Game
    @Environment(Scorebook.self) private var scorebook
    @Environment(Navigator.self) private var navigator
    @State private var action = HistoryAction()

    var body: some View {
        let conflict = scorebook.roster.conflict(in: game)
        if scorebook.isKeptAside(game.id) || conflict != nil {
            VStack(alignment: .leading, spacing: 10) {
                if scorebook.isKeptAside(game.id) {
                    keptAside
                }
                if let conflict {
                    merged(conflict)
                }
                ActionStatus(action: action)
            }
            .font(.footnote)
            .buttonStyle(.borderless)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(14)
            .background(Theme.card, in: RoundedRectangle(cornerRadius: 14))
            .padding(.bottom, 8)
        }
    }

    @ViewBuilder
    private var keptAside: some View {
        Text("The server keeps your rounds apart, as another version of this game. No round is lost.")
        HStack(spacing: 20) {
            if AppServices.history != nil {
                Button("Show versions") { navigator.path.append(.manage(game.id)) }
            }
            Button("OK") { scorebook.dismissKeptAside(game.id) }
        }
    }

    @ViewBuilder
    private func merged(_ merge: PlayerMerge) -> some View {
        Text(
            "\(scorebook.name(of: merge.from)) and \(scorebook.name(of: merge.into)) are merged, but both played this game."
        )
        if AppServices.history != nil {
            Button("Undo the merge") { Task { await undo(merge) } }
        }
    }

    private func undo(_ merge: PlayerMerge) async {
        if await action.run({ try await AppServices.history?.undo(merge) }) {
            scorebook.remove(merge)
        }
    }
}

/// The games with a notice, at the top of the list of games.
struct NoticedGames: View {
    @Environment(Scorebook.self) private var scorebook
    @Environment(Navigator.self) private var navigator

    var body: some View {
        let noticed = scorebook.games.filter { isNoticed($0) }
        if !noticed.isEmpty {
            // Its own stack, because the game cards of the list below use the same game IDs.
            VStack(spacing: 8) {
                ForEach(noticed) { row($0) }
            }
        }
    }

    private func row(_ game: Game) -> some View {
        Button {
            navigator.path = [.score(game.id)]
        } label: {
            Text(line(for: game))
                .font(.footnote)
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(14)
                .background(Theme.card, in: RoundedRectangle(cornerRadius: 14))
        }
    }

    private func isNoticed(_ game: Game) -> Bool {
        scorebook.isKeptAside(game.id) || scorebook.roster.conflict(in: game) != nil
    }

    private func line(for game: Game) -> String {
        let reason = scorebook.isKeptAside(game.id) ? "Rounds kept apart" : "Merged players in one game"
        let date = game.startedAt.formatted(.dateTime.day().month(.abbreviated))
        return "\(reason), \(date): \(scorebook.names(of: game))"
    }
}
