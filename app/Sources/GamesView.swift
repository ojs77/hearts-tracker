import HeartsCore
import SwiftUI

struct GamesView: View {
    var body: some View {
        NavigationStack {
            VStack(spacing: 12) {
                Image(systemName: "suit.heart.fill")
                    .font(.system(size: 64))
                    .foregroundStyle(Theme.deepRed)
                    .accessibilityHidden(true)
                Text("No games yet")
                    .font(.title2.bold())
                Text("First to \(GameRules.defaultTarget) points")
                    .foregroundStyle(.secondary)
            }
            .navigationTitle("Games")
            .toolbar {
                NavigationLink("Data test") { DataTestView() }
                NavigationLink("Backup") { BackupView() }
            }
        }
    }
}
