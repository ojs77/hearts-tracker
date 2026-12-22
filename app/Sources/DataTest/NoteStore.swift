import Foundation

/// Keeps the entry in a file in Application Support.
struct NoteStore: EntryStore {
    private let file = URL.applicationSupportDirectory.appending(path: "data-test-note.json")

    func load() throws -> SavedEntry? {
        do {
            return try JSONDecoder().decode(SavedEntry.self, from: Data(contentsOf: file))
        } catch CocoaError.fileReadNoSuchFile {
            return nil
        }
    }

    func save(_ entry: SavedEntry) throws {
        try FileManager.default.createDirectory(
            at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try JSONEncoder().encode(entry).write(to: file, options: .atomic)
    }
}
