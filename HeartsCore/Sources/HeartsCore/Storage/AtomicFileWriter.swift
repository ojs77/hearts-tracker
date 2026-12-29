import Foundation

#if canImport(Glibc)
    import Glibc
#elseif canImport(Darwin)
    import Darwin
#endif

/// Replaces a file in one step: a reader sees the old content or the new content, never a part.
public struct AtomicFileWriter: Sendable {
    private let beforeReplace: @Sendable () throws -> Void

    /// - Parameter beforeReplace: Runs when the new content is on disk and the old file is still in
    ///   place. Tests use it to stop a save at that point.
    public init(beforeReplace: @escaping @Sendable () throws -> Void = {}) {
        self.beforeReplace = beforeReplace
    }

    func write(_ data: Data, to url: URL) throws {
        let temporary = url.appendingPathExtension("\(UUID().uuidString).tmp")
        try writeToDisk(data, at: temporary)
        try beforeReplace()
        guard rename(temporary.path, url.path) == 0 else {
            let error = POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO)
            try? FileManager.default.removeItem(at: temporary)
            throw error
        }
    }

    private func writeToDisk(_ data: Data, at url: URL) throws {
        try Data().write(to: url)
        do {
            let handle = try FileHandle(forWritingTo: url)
            defer { try? handle.close() }
            try handle.write(contentsOf: data)
            // Without this, a power loss after the rename can leave an empty file.
            try handle.synchronize()
        } catch {
            try? FileManager.default.removeItem(at: url)
            throw error
        }
    }
}
