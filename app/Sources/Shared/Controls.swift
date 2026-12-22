import SwiftUI

/// A large button that fills the width, for use with one hand. It does not animate.
struct WideButtonStyle: ButtonStyle {
    var fill = Theme.accent
    var ink = Color.white

    func makeBody(configuration: Configuration) -> some View {
        Surface(configuration: configuration, fill: fill, ink: ink)
    }

    private struct Surface: View {
        let configuration: Configuration
        let fill: Color
        let ink: Color
        @Environment(\.isEnabled) private var isEnabled

        var body: some View {
            configuration.label
                .font(.headline)
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity, minHeight: 50)
                .padding(.horizontal, 8)
                .foregroundStyle(isEnabled ? ink : Color(uiColor: .tertiaryLabel))
                .background(isEnabled ? fill : Theme.key, in: RoundedRectangle(cornerRadius: 12))
                .opacity(configuration.isPressed ? 0.7 : 1)
        }
    }
}

extension ButtonStyle where Self == WideButtonStyle {
    static var wide: WideButtonStyle { WideButtonStyle() }
    static var wideQuiet: WideButtonStyle { WideButtonStyle(fill: Theme.key, ink: .primary) }
}

/// A row that opens something. Its texts stay separate elements for accessibility.
struct TappableRow<Content: View>: View {
    let label: String
    var identifier: String?
    let action: () -> Void
    @ViewBuilder let content: Content

    var body: some View {
        content
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
            .overlay {
                Button(action: action) { Color.clear.contentShape(Rectangle()) }
                    .buttonStyle(.plain)
                    .accessibilityLabel(label)
                    .accessibilityIdentifier(identifier ?? label)
            }
    }
}

/// The names and totals of a game side by side.
struct TotalsGrid: View {
    let entries: [(name: String, total: Int)]
    @Environment(\.dynamicTypeSize) private var textSize

    var body: some View {
        let count = textSize.isAccessibilitySize ? 2 : entries.count > 4 ? 3 : 4
        LazyVGrid(
            columns: Array(repeating: GridItem(.flexible(), alignment: .leading), count: count),
            alignment: .leading, spacing: 8
        ) {
            ForEach(entries.indices, id: \.self) { index in
                VStack(alignment: .leading, spacing: 2) {
                    Text(entries[index].name)
                        .font(.footnote)
                        .lineLimit(1)
                    Text("\(entries[index].total)")
                        .font(.title2.weight(.semibold).monospacedDigit())
                }
                .accessibilityElement(children: .combine)
            }
        }
    }
}
