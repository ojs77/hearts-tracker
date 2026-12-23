import SwiftUI

/// Follows the open game, or the game that this phone scores, while the app is in front.
struct FollowsLiveGame: ViewModifier {
    @Environment(Scorebook.self) private var scorebook
    @Environment(Navigator.self) private var navigator
    @Environment(LiveModel.self) private var live
    @Environment(\.scenePhase) private var scenePhase

    func body(content: Content) -> some View {
        content.task(id: target) { await live.follow(target) }
    }

    private var target: UUID? {
        guard scenePhase != .background, scorebook.isLoaded else { return nil }
        let open = navigator.tab == .games ? navigator.path.last?.gameID : nil
        return open
            ?? scorebook.games.first { $0.status == .active && scorebook.access(to: $0).canScore }?.id
    }
}
