import HeartsCore
import Observation

/// The chosen filters and the report that the statistics screens show.
@MainActor
@Observable
final class StatisticsModel {
    var selection = StatisticsSelection()
    /// Nil until the first calculation is complete.
    private(set) var report: StatisticsReport?

    private let calculator = StatisticsCalculator()

    func refresh(games: [Game], merges: [PlayerMerge]) async {
        let report = await calculator.report(games: games, filter: selection.filter(), merges: merges)
        // A newer request replaces this one.
        if !Task.isCancelled { self.report = report }
    }
}
