import HeartsCore
import SwiftUI

/// "Score entry A": one number for each player, the Queen, the moon and Save.
struct ScoreKeypad: View {
    @Binding var draft: RoundDraft
    let save: (Round) -> Void
    @Environment(Scorebook.self) private var scorebook
    @ScaledMetric private var keyHeight = 48.0

    var body: some View {
        VStack(spacing: 12) {
            heading
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 7), spacing: 8) {
                ForEach(0...Round.heartsInDeck, id: \.self) { numberKey($0) }
            }
            HStack(spacing: 8) {
                queenButton
                Button("Shot the moon") { draft.shootMoon() }
                    .buttonStyle(.wideQuiet)
                    .disabled(draft.selected == nil)
            }
            Button("Save round") {
                if let round = draft.round { save(round) }
            }
            .buttonStyle(.wide)
            .disabled(draft.round == nil)
        }
    }

    private var heading: some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .firstTextBaseline) {
                Text(title).font(.headline)
                Spacer()
                Text(remaining).font(.footnote).foregroundStyle(.secondary)
            }
            VStack(alignment: .leading) {
                Text(title).font(.headline)
                Text(remaining).font(.footnote).foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var title: String {
        if let selected = draft.selected { return "Hearts taken by \(scorebook.name(of: selected))" }
        if draft.round != nil { return "Adds up to 26. Ready to save." }
        if draft.heartsMissing == 0 { return "Choose who took the Queen" }
        return "Tap a player to fix the score"
    }

    private var remaining: String {
        if draft.selected != nil { return "\(draft.heartsAvailable) left" }
        return draft.heartsMissing == 0 ? "" : "\(draft.heartsMissing) hearts left"
    }

    private func numberKey(_ number: Int) -> some View {
        let possible = draft.selected != nil && number <= draft.heartsAvailable
        let chosen = draft.selected.flatMap { draft.hearts(of: $0) } == number
        return Button {
            draft.takeHearts(number)
        } label: {
            Text("\(number)")
                .font(.title3.weight(.medium).monospacedDigit())
                .lineLimit(1)
                .minimumScaleFactor(0.5)
                .frame(maxWidth: .infinity, minHeight: min(keyHeight, 58))
                .foregroundStyle(chosen ? .white : possible ? .primary : Color(uiColor: .quaternaryLabel))
                .background(chosen ? Theme.accent : Theme.key, in: RoundedRectangle(cornerRadius: 10))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!possible)
        .accessibilityIdentifier("hearts-\(number)")
        .accessibilityAddTraits(chosen ? .isSelected : [])
    }

    private var queenButton: some View {
        let on = draft.selected != nil && draft.queenHolder == draft.selected
        return Button {
            draft.toggleQueen()
        } label: {
            HStack(spacing: 8) {
                Image(systemName: "suit.spade.fill")
                Text("Queen, +13")
            }
        }
        .buttonStyle(
            on ? WideButtonStyle(fill: .primary, ink: Theme.card) : .wideQuiet
        )
        .disabled(draft.selected == nil)
        .accessibilityLabel("Queen, +13")
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}

/// The raised area at the bottom of a scoring screen.
struct BottomPanel<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        content
            .padding(.horizontal, 16)
            .padding(.top, 16)
            .padding(.bottom, 8)
            .frame(maxWidth: .infinity)
            .background {
                UnevenRoundedRectangle(topLeadingRadius: 20, topTrailingRadius: 20)
                    .fill(Theme.card)
                    .ignoresSafeArea(edges: .bottom)
            }
    }
}
