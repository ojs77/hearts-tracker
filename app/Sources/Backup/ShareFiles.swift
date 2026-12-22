import Foundation
import HeartsCore

/// Writes the files that the share sheet sends. They are temporary copies.
struct ShareFiles {
    private let directory = URL.temporaryDirectory.appending(path: "Share", directoryHint: .isDirectory)

    func write(_ export: GameExport) throws -> URL {
        let time = export.exportedAt.formatted(
            .iso8601.dateSeparator(.omitted).timeSeparator(.omitted))
        return try write(GameExportCoder().encode(export), named: "hearts-games-\(time).json")
    }

    func write(log: String) throws -> URL {
        try write(Data(log.utf8), named: "hearts-log.txt")
    }

    private func write(_ data: Data, named name: String) throws -> URL {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let url = directory.appending(path: name)
        try data.write(to: url, options: .atomic)
        return url
    }
}
