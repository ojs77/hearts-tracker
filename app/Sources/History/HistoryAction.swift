import Observation
import SwiftUI

/// One request of a screen to the server: whether it runs, and why it did not work.
@MainActor @Observable
final class HistoryAction {
    private(set) var isWorking = false
    private(set) var problem: String?

    /// - Returns: `true` when the request worked.
    @discardableResult
    func run(_ work: () async throws -> Void) async -> Bool {
        guard !isWorking else { return false }
        isWorking = true
        problem = nil
        defer { isWorking = false }
        do {
            try await work()
            return true
        } catch {
            problem = error.localizedDescription
            return false
        }
    }
}

/// The progress and the problem of a request, as rows of a list.
struct ActionStatus: View {
    let action: HistoryAction

    var body: some View {
        if action.isWorking {
            ProgressView()
        }
        if let problem = action.problem {
            Text(problem)
                .foregroundStyle(.red)
        }
    }
}
