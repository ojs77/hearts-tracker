import Foundation

/// The log that the owner can send, because there is no device debugger. It keeps the newest lines.
public actor AppLog {
    private let file: URL
    private let maximumLines: Int
    private let writer = AtomicFileWriter()

    public init(file: URL, maximumLines: Int = 500) {
        self.file = file
        self.maximumLines = maximumLines
    }

    public func record(_ event: LogEvent, at time: Date = Date()) throws {
        let line = "\(time.formatted(.iso8601)) \(event.message)"
        let lines = (storedLines() + [line]).suffix(maximumLines)
        try FileManager.default.createDirectory(
            at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try writer.write(Data(joined(lines).utf8), to: file)
    }

    public func text() -> String {
        joined(storedLines()[...])
    }

    private func storedLines() -> [String] {
        guard let data = try? Data(contentsOf: file) else { return [] }
        // Damaged bytes must not hide the rest of the log.
        return String(decoding: data, as: UTF8.self).split(separator: "\n").map(String.init)
    }

    private func joined(_ lines: ArraySlice<String>) -> String {
        lines.map { $0 + "\n" }.joined()
    }
}
