import HeartsCore
import SwiftUI

/// Every version of a game that the server keeps.
struct VersionsView: View {
    let gameID: Game.ID
    @Environment(Scorebook.self) private var scorebook
    @Environment(Navigator.self) private var navigator
    @State private var action = HistoryAction()
    @State private var list: GameVersions?

    var body: some View {
        List {
            Section { ActionStatus(action: action) }
            if let list {
                ForEach(list.versions) { version in
                    Section {
                        row(version)
                        if !version.isCurrent && !list.isDeleted {
                            Button("Use this version") { Task { await use(version, at: list.version) } }
                        }
                    }
                }
            }
        }
        .navigationTitle("Versions")
        .navigationBarTitleDisplayMode(.inline)
        .task { await load() }
    }

    private func row(_ version: GameVersion) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title(of: version))
                .font(.headline)
            Text(origin(of: version))
                .font(.footnote)
                .foregroundStyle(.secondary)
            Text(totals(of: version.game))
                .font(.subheadline)
        }
    }

    private func title(of version: GameVersion) -> String {
        let kind =
            switch version.kind {
            case "correction": "Correction"
            case "delete": "Deleted"
            case "restore": "Restored"
            case "use": "Chosen version"
            default: "Upload"
            }
        if version.isCurrent { return "\(kind), current" }
        return version.isSide ? "\(kind), kept apart" : kind
    }

    private func origin(of version: GameVersion) -> String {
        let date = version.createdAt.formatted(date: .abbreviated, time: .shortened)
        let author = version.isMine ? "you" : version.author.map { scorebook.name(of: $0) } ?? "someone"
        return "\(date), by \(author)"
    }

    private func totals(of game: Game) -> String {
        let rounds = game.rounds.count == 1 ? "1 round" : "\(game.rounds.count) rounds"
        let totals = game.players.map { "\(scorebook.name(of: $0)) \(game.totals[$0, default: 0])" }
        return "\(rounds): \(totals.joined(separator: ", "))"
    }

    private func load() async {
        await action.run { list = try await AppServices.history?.versions(of: gameID) }
    }

    private func use(_ version: GameVersion, at current: Int) async {
        let worked = await action.run { try await AppServices.history?.use(version, at: current) }
        await scorebook.adopt(gameID)
        if worked {
            navigator.path = [.score(gameID)]
        } else {
            // The list can be old. The message stays.
            list = (try? await AppServices.history?.versions(of: gameID)) ?? list
        }
    }
}
