import Foundation

/// The random ID by which the server knows this phone. It is made once and kept.
public struct DeviceIDStore: Sendable {
    public let url: URL

    public init(url: URL) {
        self.url = url
    }

    public func id() throws -> String {
        if let data = try? Data(contentsOf: url), let id = UUID(uuidString: String(decoding: data, as: UTF8.self)) {
            return id.uuidString.lowercased()
        }
        // A file that is there but cannot be read now must not get a new ID.
        if FileManager.default.fileExists(atPath: url.path) { _ = try Data(contentsOf: url) }
        let id = UUID().uuidString.lowercased()
        try FileManager.default.createDirectory(
            at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try AtomicFileWriter().write(Data(id.utf8), to: url)
        return id
    }
}
