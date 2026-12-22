import Observation

/// What the screen shows for one store: the entry that the store holds, or why it failed.
@MainActor
@Observable
final class EntrySlot {
    private(set) var entry: SavedEntry?
    private(set) var problem: String?
    private let store: any EntryStore

    init(store: any EntryStore) {
        self.store = store
    }

    func reload() {
        attempt { entry = try store.load() }
    }

    /// Reads the entry back, so that the screen shows what the store really holds.
    func save(_ new: SavedEntry) {
        attempt {
            try store.save(new)
            entry = try store.load()
        }
    }

    private func attempt(_ action: () throws -> Void) {
        do {
            try action()
            problem = nil
        } catch {
            problem = error.localizedDescription
        }
    }
}
