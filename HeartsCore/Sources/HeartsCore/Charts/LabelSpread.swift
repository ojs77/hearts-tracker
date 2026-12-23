/// Moves labels apart, so that the names at the ends of chart lines do not overlap.
public enum LabelSpread {
    /// The new position of each label, in the order of `wanted`.
    public static func positions(
        _ wanted: [Double], gap: Double, within range: ClosedRange<Double>
    ) -> [Double] {
        let order = wanted.indices.sorted { wanted[$0] < wanted[$1] }
        var result = wanted
        var lowest = range.lowerBound
        for index in order {
            result[index] = max(wanted[index], lowest)
            lowest = result[index] + gap
        }
        var highest = range.upperBound
        for index in order.reversed() {
            result[index] = min(result[index], highest)
            highest = result[index] - gap
        }
        return result
    }
}
