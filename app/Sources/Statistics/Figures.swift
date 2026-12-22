import HeartsCore

/// How the statistics screens write their numbers.
enum Figures {
    static func rating(_ value: Double) -> String {
        "\(Int(value.rounded()))"
    }

    static func percent(_ part: Double) -> String {
        part.formatted(.percent.precision(.fractionLength(0)))
    }

    static func place(_ value: Double) -> String {
        value.formatted(.number.precision(.fractionLength(1)))
    }
}
