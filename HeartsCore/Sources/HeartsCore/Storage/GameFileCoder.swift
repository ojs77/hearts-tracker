import Foundation

/// Why a game file cannot be used. Such a file is left as it is.
public enum GameFileProblem: Error, Equatable, Sendable {
    /// The file cannot be read, or its content breaks the rules.
    case damaged
    /// A newer version of the app wrote the file.
    case newerSchema(Int)
}

/// Translates between a game file and its bytes.
struct GameFileCoder {
    private struct Header: Decodable {
        let schemaVersion: Int
    }

    func encode(_ file: GameFile) throws -> Data {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.sortedKeys]
        return try encoder.encode(file)
    }

    func decode(_ data: Data) throws(GameFileProblem) -> GameFile {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        // The version is read first: a newer file can have a form that this app does not know.
        guard let header = try? decoder.decode(Header.self, from: data) else { throw .damaged }
        guard header.schemaVersion <= GameFile.currentSchemaVersion else {
            throw .newerSchema(header.schemaVersion)
        }
        guard header.schemaVersion == GameFile.currentSchemaVersion,
            let file = try? decoder.decode(GameFile.self, from: data),
            file.editCounter >= 0, file.editCounter < Int.max, file.confirmedEdit >= 0
        else { throw .damaged }
        return file
    }
}
