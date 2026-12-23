import HeartsCore
import SwiftUI

/// Follows the open game and the games that this phone scores, while the app is in front.
struct FollowsLiveGame: ViewModifier {
    @Environment(Scorebook.self) private var scorebook
    @Environment(Navigator.self) private var navigator
    @Environment(LiveModel.self) private var live
    @Environment(\.scenePhase) private var scenePhase

    func body(content: Content) -> some View {
        content.task(id: targets) { await live.follow(targets) }
    }

    private var targets: [UUID] {
        guard scenePhase != .background, scorebook.isLoaded else { return [] }
        return LiveTargets.choose(
            open: navigator.tab == .games ? navigator.path.last?.gameID : nil,
            games: scorebook.games,
            scores: { scorebook.access(to: $0).canScore },
            handingOver: scorebook.handingOver)
    }
}
