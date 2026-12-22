/// A value axis with round numbers.
public struct ChartScale: Equatable, Sendable {
    private static let steps: [Double] = [10, 25, 50, 100, 250, 500, 1_000]
    private static let maximumIntervals = 4.0

    /// Lowest first. The first and last tick are the ends of the axis.
    public let ticks: [Double]

    /// The smallest scale that holds all the values.
    public init(fitting values: [Double]) {
        let low = values.min() ?? 0
        let high = values.max() ?? 0
        func bounds(_ step: Double) -> (lower: Double, upper: Double) {
            ((low / step).rounded(.down) * step, (high / step).rounded(.up) * step)
        }
        let step =
            Self.steps.first { step in
                let ends = bounds(step)
                return (ends.upper - ends.lower) / step <= Self.maximumIntervals
            } ?? Self.steps[Self.steps.count - 1]
        var (lower, upper) = bounds(step)
        if lower == upper {
            lower -= step
            upper += step
        }
        ticks = Array(stride(from: lower, through: upper, by: step))
    }

    public var lower: Double { ticks.first ?? 0 }
    public var upper: Double { ticks.last ?? 1 }

    /// 0 at the low end of the axis and 1 at the high end.
    public func fraction(of value: Double) -> Double {
        (value - lower) / (upper - lower)
    }
}
