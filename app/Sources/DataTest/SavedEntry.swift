import Foundation

/// A test value and the time when it was saved.
struct SavedEntry: Codable, Equatable {
    let value: String
    let savedAt: Date

    /// A short random code, so that a new save is easy to tell from an old one.
    static func new() -> SavedEntry {
        SavedEntry(value: String(UUID().uuidString.prefix(8)), savedAt: .now)
    }
}

/// A place that keeps one entry. `load` returns nil if nothing was saved.
protocol EntryStore {
    func load() throws -> SavedEntry?
    func save(_ entry: SavedEntry) throws
}
