import HeartsCore
import SwiftUI

/// How the form of a player changed. 100 is average.
struct FormCard: View {
    private static let average = 100.0

    let form: [FormPoint]

    var body: some View {
        ChartCard(title: "Form, average of the last 10 games") {
            LineChart(
                lines: [
                    LineChart.Line(
                        values: form.map(\.value), colour: Theme.accent,
                        endLabel: "\(Figures.rating(form.last?.value ?? Self.average)) now")
                ],
                scale: ChartScale(fitting: form.map(\.value) + [Self.average]),
                reference: LineChart.Reference(value: Self.average, label: "Average"),
                stepLabels: months
            )
            .frame(height: 156)
            .accessibilityElement()
            .accessibilityLabel(spoken)
        }
    }

    /// Up to four months, spread over the games. A month shows once.
    private var months: [(step: Int, label: String)] {
        let last = form.count - 1
        var shown: [(step: Int, label: String)] = []
        for part in 0...3 where last >= 0 {
            let step = last * part / 3
            let label = form[step].date.formatted(.dateTime.month(.abbreviated))
            if shown.last?.label != label {
                shown.append((step, label))
            }
        }
        return shown
    }

    private var spoken: String {
        let first = Figures.rating(form.first?.value ?? Self.average)
        let last = Figures.rating(form.last?.value ?? Self.average)
        return "Form went from \(first) to \(last). 100 is average."
    }
}
