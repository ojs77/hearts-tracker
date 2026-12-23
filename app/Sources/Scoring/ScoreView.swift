import HeartsCore
import SwiftUI

/// The screen of one game: the totals, and score entry or the result.
struct ScoreView: View {
    let gameID: Game.ID
    @Environment(Scorebook.self) private var scorebook
    @Environment(Navigator.self) private var navigator
    @State private var draft: RoundDraft?

    var body: some View {
        if let game = scorebook.game(gameID) {
            screen(for: game)
        }
    }

    private func screen(for game: Game) -> some View {
        let canScore = game.status == .active && scorebook.access(to: game).canScore
        let entry = canScore ? draft ?? RoundDraft(players: game.players) : nil
        return VStack(spacing: 0) {
            ScrollView {
                VStack(spacing: 0) {
                    GameNotices(game: game)
                    ScoreTable(game: game, draft: entry) { player in
                        var changed = entry
                        changed?.select(player)
                        draft = changed
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 8)
            }
            .scrollBounceBehavior(.basedOnSize)
            BottomPanel { panel(for: game, entry: entry) }
        }
        .background(Theme.background)
        // Larger text than this would push the totals off the screen.
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
        .navigationTitle(game.status.isOpen ? "Round \(game.rounds.count + 1)" : "Game over")
        .navigationBarTitleDisplayMode(.inline)
        .navigationBarBackButtonHidden()
        .toolbar { toolbar(for: game) }
    }

    @ViewBuilder
    private func panel(for game: Game, entry: RoundDraft?) -> some View {
        if let entry {
            ScoreKeypad(
                draft: Binding(get: { entry }, set: { draft = $0 })
            ) { round in
                if scorebook.change(game.id, { try $0.add(round) }) { draft = nil }
            }
        } else if game.status == .active {
            Text("Another phone scores this game.")
                .font(.headline)
                .frame(maxWidth: .infinity, alignment: .leading)
        } else if game.needsEndDecision && scorebook.access(to: game).canCorrect {
            EndDecisionPanel(game: game)
        } else if game.status == .paused {
            VStack(alignment: .leading, spacing: 12) {
                if !scorebook.access(to: game).canScore {
                    Text("Another phone started this game. Rounds that you add here are kept apart from its rounds.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                Button("Resume game") {
                    scorebook.change(game.id) { try $0.resume() }
                }
                .buttonStyle(.wide)
            }
        } else {
            ResultPanel(game: game)
        }
    }

    @ToolbarContentBuilder
    private func toolbar(for game: Game) -> some ToolbarContent {
        ToolbarItem(placement: .topBarLeading) {
            Button("Rounds") { navigator.path.append(.rounds(game.id)) }
        }
        ToolbarItem(placement: .topBarTrailing) {
            if game.status == .active && scorebook.access(to: game).canScore {
                Button("Pause") {
                    if scorebook.change(game.id, { try $0.pause() }) { navigator.path = [] }
                }
            } else {
                Button("Done") { navigator.path = [] }
            }
        }
    }
}
