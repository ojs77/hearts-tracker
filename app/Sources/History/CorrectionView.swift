import HeartsCore
import SwiftUI

/// Corrects one round of a finished game. When no player is at the target afterwards, the person
/// chooses between reopen and count before anything is sent.
struct CorrectionView: View {
    let game: Game
    let round: Round
    let send: (Game) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var draft: RoundDraft?
    @State private var undecided: Game?

    var body: some View {
        let entry = draft ?? RoundDraft(players: game.players, editing: round)
        NavigationStack {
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
                    if let undecided {
                        decision(for: undecided)
                    } else {
                        ScoreKeypad(draft: Binding(get: { entry }, set: { draft = $0 }), save: { save($0) })
                    }
                }
            }
            .background(Theme.background)
            .dynamicTypeSize(...DynamicTypeSize.accessibility1)
            .navigationTitle("Correct round")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
            }
        }
    }

    private func decision(for corrected: Game) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("No player has reached \(corrected.rules.target) now.")
                .font(.headline)
            Button("Reopen the game") { decide(corrected) { try $0.reopen() } }
                .buttonStyle(.wide)
            Button("Count the result") { decide(corrected) { try $0.end(countingResult: true) } }
                .buttonStyle(.wideQuiet)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func save(_ round: Round) {
        var corrected = game
        guard (try? corrected.correct(round)) != nil else { return }
        if corrected.needsEndDecision {
            undecided = corrected
        } else {
            send(corrected)
        }
    }

    private func decide(_ corrected: Game, _ apply: (inout Game) throws -> Void) {
        var decided = corrected
        guard (try? apply(&decided)) != nil else { return }
        send(decided)
    }
}
