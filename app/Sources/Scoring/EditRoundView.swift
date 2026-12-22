import HeartsCore
import SwiftUI

/// Corrects one earlier round with the same entry as a new round.
struct EditRoundView: View {
    let gameID: Game.ID
    let roundID: Round.ID
    @Environment(Scorebook.self) private var scorebook
    @Environment(Navigator.self) private var navigator
    @State private var draft: RoundDraft?

    var body: some View {
        if let game = scorebook.game(gameID),
            let index = game.rounds.firstIndex(where: { $0.id == roundID })
        {
            let entry = draft ?? RoundDraft(players: game.players, editing: game.rounds[index])
            VStack(spacing: 0) {
                ScrollView {
                    ScoreTable(game: game, draft: entry) { player in
                        var changed = entry
                        changed.select(player)
                        draft = changed
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 8)
                }
                .scrollBounceBehavior(.basedOnSize)
                BottomPanel {
                    ScoreKeypad(draft: Binding(get: { entry }, set: { draft = $0 }), save: { save($0) })
                }
            }
            .background(Theme.background)
            .dynamicTypeSize(...DynamicTypeSize.accessibility1)
            .navigationTitle("Edit round \(index + 1)")
            .navigationBarTitleDisplayMode(.inline)
        }
    }

    private func save(_ round: Round) {
        if scorebook.change(gameID, { try $0.correct(round) }) {
            navigator.path.removeLast()
        }
    }
}
