import HeartsCore
import SwiftUI

struct GamesView: View {
    @Environment(Scorebook.self) private var scorebook
    @Environment(Navigator.self) private var navigator
    @Environment(SyncModel.self) private var sync

    var body: some View {
        @Bindable var navigator = navigator
        NavigationStack(path: $navigator.path) {
            content
                .background(Theme.background)
                .safeAreaInset(edge: .bottom, spacing: 0) {
                    VStack(spacing: 0) {
                        syncLine
                        newGameButton
                        TabBar()
                    }
                }
                .navigationTitle("Games")
                .toolbar {
                    NavigationLink("Data test") { DataTestView() }
                    NavigationLink("Backup") { BackupView() }
                    NavigationLink {
                        AccountView()
                    } label: {
                        Label("Account", systemImage: "person.crop.circle")
                    }
                }
                .navigationDestination(for: Route.self, destination: destination)
        }
        .alert(
            "Something went wrong",
            isPresented: Binding(
                get: { scorebook.failure != nil }, set: { if !$0 { scorebook.failure = nil } })
        ) {
        } message: {
            Text(scorebook.failure ?? "")
        }
    }

    @ViewBuilder
    private var content: some View {
        if !scorebook.isLoaded {
            Color.clear
        } else if scorebook.games.isEmpty && scorebook.fileProblems.isEmpty {
            NoGamesView()
        } else {
            GameList()
        }
    }

    @ViewBuilder
    private var syncLine: some View {
        if let line = sync.status?.line {
            Text(line)
                .font(.footnote)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .dynamicTypeSize(...DynamicTypeSize.accessibility1)
                .frame(maxWidth: .infinity)
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .background(Theme.background)
        }
    }

    private var newGameButton: some View {
        Button("New game") { navigator.path = [.newGame] }
            .buttonStyle(WideButtonStyle(fill: .primary, ink: Color(uiColor: .systemBackground)))
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .background(Theme.background)
    }

    @ViewBuilder
    private func destination(_ route: Route) -> some View {
        switch route {
        case .newGame: NewGameView()
        case .score(let id): ScoreView(gameID: id).id(id)
        case .rounds(let id): RoundsView(gameID: id)
        case .editRound(let game, let round): EditRoundView(gameID: game, roundID: round)
        case .manage(let id): ManageGameView(gameID: id)
        }
    }
}

private struct NoGamesView: View {
    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: "suit.heart.fill")
                .font(.system(size: 64))
                .foregroundStyle(Theme.accent)
                .accessibilityHidden(true)
            Text("No games yet")
                .font(.title2.bold())
            Text("First to \(GameRules.defaultTarget) points")
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
