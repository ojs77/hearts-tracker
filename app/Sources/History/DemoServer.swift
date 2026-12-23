#if DEBUG
    import Foundation
    import HeartsCore

    /// Answers the history requests in the UI tests, which have no server. It takes every change.
    /// It is not part of a release build.
    struct DemoServer: APITransport {
        struct Tokens: SessionTokenStore {
            func load() throws -> String? { "demo" }
            func save(_ token: String) throws {}
            func delete() throws {}
        }

        static let url = URL(string: "https://demo.invalid")!
        static var isRequested: Bool { UserDefaults.standard.string(forKey: "uiTestSample") == "server" }

        func send(_ request: APIRequest) async throws -> APIResponse {
            let parts = request.url.pathComponents
            guard let index = parts.firstIndex(of: "games"), parts.count > index + 1,
                let id = UUID(uuidString: parts[index + 1])
            else { return APIResponse(status: 404, body: Data(), headers: [:]) }

            let file = try await AppServices.gameStore.load(id)
            let version = file.serverVersion ?? 1
            var game = try json(file.game)
            var next = version
            if request.method == "POST" {
                next += 1
                // A correction holds the new game.
                let object = request.body.flatMap { try? JSONSerialization.jsonObject(with: $0) }
                if let sent = (object as? [String: Any])?["game"] { game = sent }
            }
            let body: [String: Any] = [
                "result": "corrected",
                "game": ["id": id.uuidString, "version": next, "schemaVersion": 1, "game": game],
            ]
            return APIResponse(status: 200, body: try JSONSerialization.data(withJSONObject: body), headers: [:])
        }

        private func json(_ game: Game) throws -> Any {
            let encoder = JSONEncoder()
            encoder.dateEncodingStrategy = .iso8601
            return try JSONSerialization.jsonObject(with: encoder.encode(game))
        }
    }
#endif
