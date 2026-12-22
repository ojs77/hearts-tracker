import Foundation

/// Why an export cannot be read.
public enum GameExportProblem: Error, Equatable, Sendable {
    case damaged
    /// A newer version of the app wrote the export.
    case newerFormat(Int)
}

/// Translates between an export and the bytes of its file.
public struct GameExportCoder: Sendable {
    private struct Header: Decodable {
        let formatVersion: Int
    }

    public init() {}

    public func encode(_ export: GameExport) throws -> Data {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.sortedKeys, .prettyPrinted]
        return try encoder.encode(export)
    }

    public func decode(_ data: Data) throws(GameExportProblem) -> GameExport {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        guard let header = try? decoder.decode(Header.self, from: data) else { throw .damaged }
        guard header.formatVersion <= GameExport.currentFormatVersion else {
            throw .newerFormat(header.formatVersion)
        }
        guard header.formatVersion == GameExport.currentFormatVersion,
            let export = try? decoder.decode(GameExport.self, from: data),
            export.games.allSatisfy({ $0.schemaVersion == GameFile.currentSchemaVersion })
        else { throw .damaged }
        return export
    }
}
