import HeartsCore
import SwiftUI

/// The games that the owner can restore.
struct DeletedGamesView: View {
    @Environment(Scorebook.self) private var scorebook
    @State private var action = HistoryAction()
    @State private var games: [ServerGame]?

    var body: some View {
        List {
            Section { ActionStatus(action: action) }
            if let games {
                if games.isEmpty {
                    Text("No deleted games")
                }
                ForEach(games, id: \.game.id) { deleted in
                    Section {
                        VStack(alignment: .leading, spacing: 3) {
                            Text(scorebook.names(of: deleted.game))
                            Text(deleted.game.startedAt.formatted(date: .abbreviated, time: .shortened))
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                        }
                        Button("Restore game") { Task { await restore(deleted.game.id) } }
                    }
                }
            }
        }
        .navigationTitle("Deleted games")
        .navigationBarTitleDisplayMode(.inline)
        .task { await load() }
    }

    private func load() async {
        await action.run { games = try await AppServices.history?.deletedGames() }
    }

    private func restore(_ id: Game.ID) async {
        let worked = await action.run { try await AppServices.history?.restore(id) }
        await scorebook.adopt(id)
        if worked { await load() }
    }
}
