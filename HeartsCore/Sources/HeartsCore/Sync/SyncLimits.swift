import Foundation

/// What the server asked the phone to stop, and until when.
struct SyncLimits {
    private var uploadsAfter = Date.distantPast
    private var requestsAfter = Date.distantPast
    private(set) var isBlocked = false

    mutating func block() {
        isBlocked = true
    }

    /// A block is checked again when the user comes back, not after each save.
    mutating func begin(_ trigger: SyncTrigger) {
        if trigger != .saved && trigger != .retry { isBlocked = false }
    }

    mutating func wait(seconds: Int, allRequests: Bool, from now: Date) {
        let until = now.addingTimeInterval(TimeInterval(seconds))
        uploadsAfter = max(uploadsAfter, until)
        if allRequests { requestsAfter = max(requestsAfter, until) }
    }

    func mayDownload(at now: Date) -> Bool { now >= requestsAfter }

    func uploadsWaitUntil(_ now: Date) -> Date? { now < uploadsAfter ? uploadsAfter : nil }
}
