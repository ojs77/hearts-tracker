import Foundation

/// The games that a phone checks while the app is in front: the open one, and every game that it
/// still has to answer for, so that a take-over is answered also when another game is shown.
public enum LiveTargets {
    /// Each check is a request every few seconds, and the server limits the requests.
    private static let most = 3

    /// - Parameter games: Newest first.
    public static func choose(
        open: UUID?, games: [Game], scores: (Game) -> Bool, handingOver: Set<UUID>
    ) -> [UUID] {
        let own = games.filter { handingOver.contains($0.id) || $0.status == .active && scores($0) }
        let others = own.map(\.id).filter { $0 != open }
        return Array(((open.map { [$0] } ?? []) + others).prefix(most))
    }
}