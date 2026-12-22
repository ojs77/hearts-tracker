import HeartsCore
import Observation
import SwiftUI

enum Route: Hashable {
    case newGame
    case score(Game.ID)
    case rounds(Game.ID)
    case editRound(Game.ID, Round.ID)

    var gameID: Game.ID? {
        switch self {
        case .newGame: nil
        case .score(let id), .rounds(let id), .editRound(let id, _): id
        }
    }
}

/// Which screens are open.
@MainActor
@Observable
final class Navigator {
    var path: [Route] = []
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
