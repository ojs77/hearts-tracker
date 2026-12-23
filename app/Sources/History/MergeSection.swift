import HeartsCore
import SwiftUI

/// Two names for one person: merge another player into this one, or undo that.
struct MergeSection: View {
    let player: PlayerID
    @Environment(Scorebook.self) private var scorebook
    @State private var action = HistoryAction()
    @State private var chosen: Player?

    var body: some View {
        if AppServices.history != nil {
            VStack(alignment: .leading, spacing: 10) {
                Text("Same person")
                    .font(.title3.bold())
                    .accessibilityAddTraits(.isHeader)
                ForEach(scorebook.roster.merges.filter { $0.into == player }) { merge in
                    HStack {
                        Text("Includes \(scorebook.name(of: merge.from))")
                        Spacer()
                        Button("Undo") { Task { await undo(merge) } }
                            .accessibilityLabel("Undo the merge of \(scorebook.name(of: merge.from))")
                    }
                }
                if !others.isEmpty && scorebook.roster.survivor(of: player) == player {
                    Menu("Merge another player into this one") {
                        ForEach(others) { other in
                            Button(other.name) { chosen = other }
                        }
                    }
                }
                ActionStatus(action: action)
            }
            .confirmationDialog(
                "Merge players", isPresented: Binding(get: { chosen != nil }, set: { if !$0 { chosen = nil } }),
                titleVisibility: .visible, presenting: chosen
            ) { other in
                Button("Merge \(other.name)") { Task { await merge(other.id) } }
            } message: { other in
                Text(
                    "\(other.name) then counts as \(scorebook.name(of: player)) in the statistics. Games do not change, and you can undo this."
                )
            }
        }
    }

    private var others: [Player] {
        scorebook.roster.unmerged.filter { $0.id != player }
    }

    private func merge(_ other: PlayerID) async {
        await action.run {
            guard let history = AppServices.history else { return }
            scorebook.add(try await history.merge(other, into: player))
        }
    }

    private func undo(_ merge: PlayerMerge) async {
        if await action.run({ try await AppServices.history?.undo(merge) }) {
            scorebook.remove(merge)
        }
    }
}
