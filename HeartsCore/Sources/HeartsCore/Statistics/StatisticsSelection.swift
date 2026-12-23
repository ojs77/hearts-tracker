import Foundation

/// The period that the user can choose.
public enum DateRange: CaseIterable, Sendable {
    case allTime, last30Days, last3Months, last12Months

    /// Nil for all time.
    func start(now: Date, calendar: Calendar) -> Date? {
        switch self {
        case .allTime: nil
        case .last30Days: calendar.date(byAdding: .day, value: -30, to: now)
        case .last3Months: calendar.date(byAdding: .month, value: -3, to: now)
        case .last12Months: calendar.date(byAdding: .month, value: -12, to: now)
        }
    }
}

/// The filters as the user chose them. A period moves with the present time.
public struct StatisticsSelection: Hashable, Sendable {
    public var range: DateRange
    /// Nil for any table size.
    public var playerCount: Int?

    public init(range: DateRange = .allTime, playerCount: Int? = nil) {
        self.range = range
        self.playerCount = playerCount
    }

    public var isFiltering: Bool { self != StatisticsSelection() }

    public func filter(now: Date = Date(), calendar: Calendar = .current) -> StatisticsFilter {
        StatisticsFilter(from: range.start(now: now, calendar: calendar), playerCount: playerCount)
    }
}
