import HeartsCore
import SwiftUI

/// Changes to a game on the server: correct a round, delete the game, or use another version.
struct ManageGameView: View {
    let gameID: Game.ID
    @Environment(Scorebook.self) private var scorebook
    @Environment(Navigator.self) private var navigator
    @State private var action = HistoryAction()
    /// The server version that a change names.
    @State private var base: ServerGame?
    @State private var correcting: Round?
    @State private var isDeleting = false

    var body: some View {
        List {
            Section { ActionStatus(action: action) }
            if let base {
                if !base.game.status.isOpen {
                    rounds(of: base.game)
                    deletion
                }
                Section {
                    NavigationLink("Versions") { VersionsView(gameID: gameID) }
                }
            }
        }
        .navigationTitle("Change game")
        .navigationBarTitleDisplayMode(.inline)
        .task { await load() }
        .sheet(item: $correcting) { round in
            if let base {
                CorrectionView(game: base.game, round: round) { corrected in
                    correcting = nil
                    Task { await send(corrected, from: base) }
                }
            }
        }
    }

    private func rounds(of game: Game) -> some View {
        Section {
            ForEach(Array(game.rounds.enumerated()), id: \.element.id) { index, round in
                Button {
                    correcting = round
                } label: {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Correct round \(index + 1)")
                        Text(points(of: round, in: game))
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                }
                .accessibilityIdentifier("correct-round-\(index + 1)")
            }
        } header: {
            Text("Rounds")
        } footer: {
            Text("A correction changes the game for everyone.")
        }
    }

    private var deletion: some View {
        Section {
            Button("Delete game", role: .destructive) { isDeleting = true }
                .confirmationDialog("Delete game", isPresented: $isDeleting, titleVisibility: .visible) {
                    Button("Delete for everyone", role: .destructive) { Task { await delete() } }
                } message: {
                    Text("The owner can restore a deleted game.")
                }
        }
    }

    private func points(of round: Round, in game: Game) -> String {
        game.players.map { "\(scorebook.name(of: $0)) \(round.points(for: $0))" }.joined(separator: ", ")
    }

    private func load() async {
        await action.run {
            guard let history = AppServices.history else { return }
            base = try await history.open(gameID)
        }
        await scorebook.adopt(gameID)
    }

    private func send(_ game: Game, from base: ServerGame) async {
        let worked = await action.run { try await AppServices.history?.correct(base, to: game) }
        let problem = action.problem
        await scorebook.adopt(gameID)
        // A reopened game is scored again on the score screen.
        if worked && game.status == .active {
            navigator.path = [.score(gameID)]
        } else if worked {
            await load()
        } else if problem == HistoryError.changed.localizedDescription {
            // Show the new version and keep the message.
            self.base = try? await AppServices.history?.open(gameID)
        }
    }

    private func delete() async {
        guard let base else { return }
        let worked = await action.run { try await AppServices.history?.delete(base) }
        await scorebook.adopt(gameID)
        if worked { navigator.path = [] }
    }
}
