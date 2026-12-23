import HeartsCore
import SwiftUI

/// "This is me": the player that belongs to the signed-in account.
struct PlayerLinkSection: View {
    let model: AccountModel
    let account: Account
    @Environment(Scorebook.self) private var scorebook

    var body: some View {
        Section {
            Picker("This is me", selection: selection) {
                Text("Nobody").tag(PlayerID?.none)
                ForEach(scorebook.roster.unmerged) { player in
                    Text(player.name).tag(PlayerID?.some(player.id))
                }
            }
            NavigationLink("Deleted games") { DeletedGamesView() }
        } footer: {
            Text("The link is private. Versions of a game show the player of their author.")
        }
    }

    private var selection: Binding<PlayerID?> {
        Binding(get: { account.playerId }, set: { player in Task { await model.link(player) } })
    }
}
