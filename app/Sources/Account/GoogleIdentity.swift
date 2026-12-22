import GoogleSignIn
import UIKit

/// Asks Google for an ID token. It requests no scope beyond the library's basic sign-in.
@MainActor
struct GoogleIdentity {
    struct NoIDToken: LocalizedError {
        var errorDescription: String? { "Google did not give an ID token." }
    }

    struct NoWindow: LocalizedError {
        var errorDescription: String? { "The Google sign-in page cannot be shown." }
    }

    let clientID: String

    /// - Returns: `nil` when the person cancels.
    func idToken() async throws -> String? {
        guard let presenter else { throw NoWindow() }
        // No server client ID: the server accepts tokens made for the iOS client.
        GIDSignIn.sharedInstance.configuration = GIDConfiguration(clientID: clientID)
        return try await withCheckedThrowingContinuation { continuation in
            GIDSignIn.sharedInstance.signIn(withPresenting: presenter) { result, error in
                if let error = error as? GIDSignInError, error.code == .canceled {
                    continuation.resume(returning: nil)
                } else if let error {
                    continuation.resume(throwing: error)
                } else if let token = result?.user.idToken?.tokenString {
                    continuation.resume(returning: token)
                } else {
                    continuation.resume(throwing: NoIDToken())
                }
            }
        }
    }

    func signOut() {
        GIDSignIn.sharedInstance.signOut()
    }

    private var presenter: UIViewController? {
        let window = UIApplication.shared.connectedScenes
            .compactMap { ($0 as? UIWindowScene)?.keyWindow }
            .first
        var controller = window?.rootViewController
        while let next = controller?.presentedViewController { controller = next }
        return controller
    }
}
