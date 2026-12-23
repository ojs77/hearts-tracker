import HeartsCore
import SwiftUI

/// Lines over equal steps, with a value axis, one dashed reference line and a label at the end.
struct LineChart: View {
    struct Line {
        /// One value for each step from the start.
        let values: [Double]
        let colour: Color
        let endLabel: String
    }

    struct Reference {
        let value: Double
        let label: String
    }

    let lines: [Line]
    let scale: ChartScale
    let reference: Reference
    /// Labels below the steps with these numbers.
    let stepLabels: [(step: Int, label: String)]

    private let left = 30.0
    private let right = 88.0
    private let top = 10.0
    private let bottom = 22.0
    private let labelGap = 16.0

    var body: some View {
        Canvas { context, size in
            let plot = CGRect(
                x: left, y: top, width: size.width - left - right, height: size.height - top - bottom)
            drawAxes(in: context, plot: plot)
            drawLines(in: context, plot: plot)
            drawEndLabels(in: context, plot: plot)
        }
        .dynamicTypeSize(.large)
    }

    private var steps: Int { max((lines.map(\.values.count).max() ?? 1) - 1, 1) }

    private func x(_ step: Int, in plot: CGRect) -> Double {
        plot.minX + plot.width * Double(step) / Double(steps)
    }

    private func y(_ value: Double, in plot: CGRect) -> Double {
        plot.maxY - plot.height * scale.fraction(of: value)
    }

    private func drawAxes(in context: GraphicsContext, plot: CGRect) {
        for tick in scale.ticks where tick != reference.value {
            context.stroke(horizontal(y(tick, in: plot), plot), with: .color(Theme.line), lineWidth: 1)
            context.draw(
                small("\(Int(tick))"), at: CGPoint(x: plot.minX - 5, y: y(tick, in: plot)),
                anchor: .trailing)
        }
        context.stroke(
            horizontal(y(reference.value, in: plot), plot), with: .color(.secondary),
            style: StrokeStyle(lineWidth: 1.5, dash: [6, 4]))
        for (step, label) in stepLabels {
            context.draw(
                small(label), at: CGPoint(x: x(step, in: plot), y: plot.maxY + 6), anchor: .top)
        }
    }

    private func drawLines(in context: GraphicsContext, plot: CGRect) {
        for line in lines {
            let points = line.values.enumerated().map { step, value in
                CGPoint(x: x(step, in: plot), y: y(value, in: plot))
            }
            var path = Path()
            path.addLines(points)
            context.stroke(
                path, with: .color(line.colour),
                style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
        }
        for line in lines {
            guard let last = line.values.last else { continue }
            let centre = CGPoint(x: x(line.values.count - 1, in: plot), y: y(last, in: plot))
            let dot = Path(ellipseIn: CGRect(x: centre.x - 5, y: centre.y - 5, width: 10, height: 10))
            context.fill(dot, with: .color(line.colour))
            context.stroke(dot, with: .color(Theme.card), lineWidth: 2)
        }
    }

    /// The labels of the lines and of the reference line move apart where they would overlap.
    private func drawEndLabels(in context: GraphicsContext, plot: CGRect) {
        let wanted = lines.map { y($0.values.last ?? 0, in: plot) } + [y(reference.value, in: plot)]
        let places = LabelSpread.positions(
            wanted, gap: labelGap, within: plot.minY - 4...plot.maxY + 4)
        for (line, place) in zip(lines, places) {
            // A label that moved keeps a link to its line, also when another line hides that one.
            let end = y(line.values.last ?? 0, in: plot)
            if abs(place - end) > 1 {
                var link = Path()
                link.move(to: CGPoint(x: x(line.values.count - 1, in: plot) + 5, y: end))
                link.addLine(to: CGPoint(x: plot.maxX + 8, y: place))
                context.stroke(link, with: .color(line.colour), lineWidth: 1.5)
            }
            context.draw(
                Text(line.endLabel).font(.footnote.weight(.semibold)).foregroundStyle(Color.primary),
                at: CGPoint(x: plot.maxX + 10, y: place), anchor: .leading)
        }
        if let place = places.last {
            context.draw(
                small(reference.label), at: CGPoint(x: plot.maxX + 10, y: place), anchor: .leading)
        }
    }

    private func horizontal(_ height: Double, _ plot: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: plot.minX, y: height))
        path.addLine(to: CGPoint(x: plot.maxX, y: height))
        return path
    }

    private func small(_ text: String) -> Text {
        Text(text).font(.caption2).foregroundStyle(Color.secondary)
    }
}

/// A card with a title above a chart.
struct ChartCard<Content: View>: View {
    let title: String
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(.subheadline.weight(.semibold))
            content
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: 14))
    }
}
