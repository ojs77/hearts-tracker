import Foundation

/// Changes to shared history. Each needs a connection; the reply of the server is then kept
/// in the game files.
public actor GameHistory {
    private let api: HistoryAPI
    private let tokens: any SessionTokenStore
    private let games: GameStore
    private let device: DeviceIDStore

    public init(
        baseURL: URL, transport: any APITransport, tokens: any SessionTokenStore,
        games: GameStore, device: DeviceIDStore
    ) {
        api = HistoryAPI(baseURL: baseURL, transport: transport)
        self.tokens = tokens
        self.games = games
        self.device = device
    }

    /// The game as the server has it now, which a change then names.
    public func open(_ id: UUID) async throws -> ServerGame {
        try await requireUploaded(id)
        let remote = try await api.game(id)
        guard remote.schemaVersion == GameFile.currentSchemaVersion else { throw HistoryError.newerVersion }
        try await keep(remote)
        return ServerGame(version: remote.version, game: remote.game)
    }

    public func correct(_ base: ServerGame, to game: Game) async throws {
        try await change(base.game.id) { token in
            try await self.api.correct(
                game, at: base.version, deviceID: try self.device.id(), token: token)
        }
    }

    public func delete(_ base: ServerGame) async throws {
        try await change(base.game.id) { token in
            try await self.api.delete(base.game.id, at: base.version, token: token)
        }
        _ = try await games.hideDeleted(base.game.id)
    }

    /// Only the owner can do this.
    public func restore(_ id: UUID) async throws {
        try await change(id) { token in try await self.api.restore(id, token: token) }
    }

    /// - Parameter version: The current version of the game that the person saw.
    public func use(_ chosen: GameVersion, at version: Int) async throws {
        let id = chosen.game.id
        try await change(id) { token in
            try await self.api.use(
                chosen.id, of: id, at: version, deviceID: try self.device.id(), token: token)
        }
    }

    public func versions(of id: UUID) async throws -> GameVersions {
        try await signedIn { try await self.api.versions(of: id, token: $0) }
    }

    /// Only the owner can see these.
    public func deletedGames() async throws -> [ServerGame] {
        let remote = try await signedIn { try await self.api.deletedGames(token: $0) }
        return remote.map { ServerGame(version: $0.version, game: $0.game) }
    }

    public func merge(_ from: PlayerID, into: PlayerID) async throws -> PlayerMerge {
        try await signedIn { try await self.api.merge(from, into: into, token: $0) }
    }

    public func undo(_ merge: PlayerMerge) async throws {
        try await signedIn { try await self.api.undo(merge.id, token: $0) }
    }

    /// Runs a change of one game and keeps what the server answers.
    private func change(
        _ id: UUID, _ request: (String) async throws -> HistoryAPI.Change
    ) async throws {
        try await requireUploaded(id)
        let reply: HistoryAPI.Change
        do {
            reply = try await signedIn(request)
        } catch let conflict as HistoryAPI.Conflict {
            try await keep(conflict.current)
            throw HistoryError.changed
        }
        try await keep(reply.game)
        if let control = reply.control {
            try await games.takeControl(
                of: reply.game.game, version: reply.game.version,
                scorerNumber: control.scorerNumber, editCounter: control.editCounter)
        }
    }

    /// A change on the server must not pass over edits that only this phone has.
    private func requireUploaded(_ id: UUID) async throws {
        if let file = try? await games.load(id), file.isWaitingForUpload {
            throw HistoryError.notUploaded
        }
    }

    private func keep(_ remote: RemoteGame) async throws {
        _ = try await games.apply(download: remote.game, version: remote.version)
    }

    private func signedIn<Value: Sendable>(
        _ request: (String) async throws -> Value
    ) async throws -> Value {
        guard let token = try tokens.load() else { throw HistoryError.signedOut }
        do {
            return try await request(token)
        } catch HistoryError.signedOut {
            // A new sign-in can have replaced the token during the request.
            if (try? tokens.load()) == token { try? tokens.delete() }
            throw HistoryError.signedOut
        }
    }
}
