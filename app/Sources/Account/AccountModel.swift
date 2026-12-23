import Foundation
import HeartsCore
import Observation

/// What the Account screen shows and does, in a build that has sign-in.
@MainActor @Observable
final class AccountModel {
    enum State: Equatable {
        case working
        case signedOut
        /// The phone holds a session that the server did not confirm this time.
        case unconfirmed
        case signedIn(Account)
    }

    private(set) var state = State.working
    private(set) var problem: String?

    private let google: GoogleIdentity
    private let session: AccountSession
    private let log = AppServices.log

    init(configuration: SignInConfiguration) {
        google = GoogleIdentity(clientID: configuration.clientID)
        session = AccountSession(
            baseURL: configuration.apiBaseURL, transport: URLSessionTransport(),
            tokens: KeychainSessionTokenStore())
    }

    func check() async {
        await perform { try await self.session.currentAccount() }
    }

    func signIn() async {
        await perform {
            guard let idToken = try await self.google.idToken() else { return nil }
            return try await self.session.signIn(idToken: idToken)
        }
    }

    /// "This is me". The signed-in state stays when the server refuses the link.
    func link(_ player: PlayerID?) async {
        problem = nil
        do {
            if let player {
                state = .signedIn(try await session.link(player))
            } else {
                state = .signedIn(try await session.unlink())
            }
        } catch {
            problem = error.localizedDescription
            if !session.isSignedIn { state = .signedOut }
            try? await log.record(.failed(.signIn, ErrorCode(error)))
        }
    }

    func signOut() {
        do {
            try session.signOut()
            google.signOut()
            state = .signedOut
            problem = nil
        } catch {
            problem = error.localizedDescription
        }
    }

    private func perform(_ work: () async throws -> Account?) async {
        state = .working
        problem = nil
        do {
            if let account = try await work() {
                state = .signedIn(account)
            } else {
                state = idleState
            }
        } catch {
            problem = error.localizedDescription
            state = idleState
            try? await log.record(.failed(.signIn, ErrorCode(error)))
        }
    }

    private var idleState: State {
        session.isSignedIn ? .unconfirmed : .signedOut
    }
}
