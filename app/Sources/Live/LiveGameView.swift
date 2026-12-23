import HeartsCore
import SwiftUI

/// The rounds of a game that another phone scores, with the live mark.
struct LiveGameView: View {
    let game: Game
    @Environment(LiveModel.self) private var live

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if case .watching(let isLive, _) = live.states[game.id] {
                LiveMark(isLive: isLive)
            }
            if game.rounds.isEmpty {
                ScoreTable(game: game, draft: nil) { _ in }
            } else {
                RunningTotalsCard(game: game)
                RoundTable(game: game)
                Text("Bold shows who took the Queen of Spades.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
    }
}

private struct LiveMark: View {
    let isLive: Bool

    var body: some View {
        HStack(spacing: 6) {
            Circle()
                .fill(isLive ? Color.green : Color.gray)
                .frame(width: 8, height: 8)
                .accessibilityHidden(true)
            Text(isLive ? "Live" : "Not live")
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .trailing)
    }
}

/// Who scores, and the way to take over.
struct TakeOverPanel: View {
    let game: Game
    @Environment(Scorebook.self) private var scorebook
    @Environment(LiveModel.self) private var live

    var body: some View {
        let state = live.states[game.id] ?? .watching(isLive: false, scorer: nil)
        VStack(alignment: .leading, spacing: 12) {
            Text(state.notice { scorebook.name(of: $0) })
                .font(.headline)
            if let problem = live.problems[game.id] {
                Text(problem.message)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            if case .asking = state {
                Button("Cancel") { Task { await live.cancelTakeOver(game.id) } }
                    .buttonStyle(.wideQuiet)
            } else if game.status == .paused {
                Button("Resume game") { Task { await live.resume(game.id) } }
                    .buttonStyle(.wide)
            } else {
                Button("Take over scoring") { Task { await live.takeOver(game.id) } }
                    .buttonStyle(.wide)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// The scorer's phone while the server has not confirmed the handover.
struct HandingOverPanel: View {
    let game: Game
    @Environment(LiveModel.self) private var live

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(LiveState.handingOver.notice { _ in "" })
                .font(.headline)
            Text("Wait for the connection, or keep scoring on this phone.")
                .font(.footnote)
                .foregroundStyle(.secondary)
            Button("Keep scoring here") { Task { await live.keepScoring(game.id) } }
                .buttonStyle(.wideQuiet)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
