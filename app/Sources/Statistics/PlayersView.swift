import HeartsCore
import SwiftUI

/// Every player by name. A tap opens the player page.
struct PlayersView: View {
    @Environment(Scorebook.self) private var scorebook
    @Environment(Navigator.self) private var navigator
    @Environment(StatisticsModel.self) private var statistics

    var body: some View {
        @Bindable var navigator = navigator
        NavigationStack(path: $navigator.playersPath) {
            ScrollView {
                if players.isEmpty {
                    Text("No players yet")
                        .foregroundStyle(.secondary)
                        .padding(16)
                } else {
                    list
                }
            }
            .background(Theme.background)
            .safeAreaInset(edge: .bottom, spacing: 0) { TabBar() }
            .navigationTitle("Players")
            .navigationDestination(for: PlayerID.self) { PlayerView(player: $0) }
        }
    }

    private var players: [Player] {
        scorebook.roster.unmerged.sorted {
            $0.name.localizedStandardCompare($1.name) == .orderedAscending
        }
    }

    private var list: some View {
        LazyVStack(spacing: 0) {
            ForEach(players) { player in
                TappableRow(label: "Open \(player.name)", action: { navigator.playersPath.append(player.id) }) {
                    HStack {
                        Text(player.name)
                        Spacer()
                        Image(systemName: "chevron.right")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                            .accessibilityHidden(true)
                    }
                }
                if player.id != players.last?.id { Divider() }
            }
        }
        .background(Theme.card, in: RoundedRectangle(cornerRadius: 14))
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
    }
}
