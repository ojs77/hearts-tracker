import HeartsCore
import Observation
import SwiftUI

enum Route: Hashable {
    case newGame
    case score(Game.ID)
    case rounds(Game.ID)
    case editRound(Game.ID, Round.ID)
    /// Changes on the server.
    case manage(Game.ID)

    var gameID: Game.ID? {
        switch self {
        case .newGame: nil
        case .score(let id), .rounds(let id), .editRound(let id, _), .manage(let id): id
        }
    }
}

enum AppTab: CaseIterable {
    case games, leaderboard, players

    var title: String {
        switch self {
        case .games: "Games"
        case .leaderboard: "Leaderboard"
        case .players: "Players"
        }
    }
}

/// Which screens are open.
@MainActor
@Observable
final class Navigator {
    private(set) var tab = AppTab.games
    /// The screens above the Games tab.
    var path: [Route] = []
    var leaderboardPath: [PlayerID] = []
    var playersPath: [PlayerID] = []

    /// A tap on the open tab goes back to its first screen.
    func show(_ newTab: AppTab) {
        if tab == newTab {
            switch newTab {
            case .games: path = []
            case .leaderboard: leaderboardPath = []
            case .players: playersPath = []
            }
        }
        tab = newTab
    }

    /// Opens the rounds and the chart of a game from a statistics screen.
    func showRounds(of game: Game.ID) {
        path = [.score(game), .rounds(game)]
        tab = .games
    }
}

/// Keeps the screen on while a screen of an active game is open.
struct ScreenStaysOnWhileScoring: ViewModifier {
    @Environment(Scorebook.self) private var scorebook
    @Environment(Navigator.self) private var navigator

    func body(content: Content) -> some View {
        content.onChange(of: isScoring, initial: true) {
            UIApplication.shared.isIdleTimerDisabled = isScoring
        }
    }

    private var isScoring: Bool {
        navigator.path.contains { route in
            route.gameID.flatMap { scorebook.game($0) }?.status == .active
        }
    }
}
