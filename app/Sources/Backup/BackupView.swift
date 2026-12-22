import SwiftUI

/// Keeps a copy of the games outside the app, and shows the state of the phone.
struct BackupView: View {
    @State private var model = BackupModel()
    private let expiry = AppSignature().expirationDate

    var body: some View {
        List {
            Section {
                if let file = model.gamesFile {
                    ShareLink("Export games", item: file)
                        .accessibilityIdentifier("share-games")
                }
                if let problem = model.problem {
                    Text(problem)
                        .foregroundStyle(.red)
                }
            } footer: {
                Text(
                    "The file holds each game that is not uploaded, and the names of \(model.exportedPlayers) players. Keep it outside this app."
                )
            }
            Section("Games not uploaded") {
                Text(model.gamesNotUploaded.map(String.init) ?? "Unknown")
                    .accessibilityIdentifier("games-not-uploaded")
                if model.unreadableFiles > 0 {
                    Text("Files that cannot be read: \(model.unreadableFiles). The export includes them.")
                        .foregroundStyle(.red)
                }
            }
            Section("App signature expires") {
                Text(expiry?.formatted(date: .long, time: .shortened) ?? "Unknown")
                    .accessibilityIdentifier("signature-expiry")
            }
            Section {
                if let file = model.logFile {
                    ShareLink("Send app log", item: file)
                        .accessibilityIdentifier("share-log")
                }
            }
        }
        .navigationTitle("Backup")
        .task { await model.load() }
    }
}
