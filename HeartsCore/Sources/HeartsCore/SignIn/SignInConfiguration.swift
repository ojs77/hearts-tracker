import Foundation

/// The values that the build puts into the app for sign-in. A build without them has no sign-in.
public struct SignInConfiguration: Equatable, Sendable {
    public let clientID: String
    public let apiBaseURL: URL

    private static let clientSuffix = ".apps.googleusercontent.com"

    /// - Parameter info: The app's `Info.plist`.
    public init?(info: [String: Any]) {
        guard let clientID = info["GIDClientID"] as? String, clientID.hasSuffix(Self.clientSuffix),
            let address = info["HeartsAPIBaseURL"] as? String, let url = URL(string: address),
            url.scheme == "https", url.host()?.isEmpty == false
        else { return nil }
        // The Google library stops the app when the reversed client ID is not a URL scheme of the app.
        let scheme = "com.googleusercontent.apps." + clientID.dropLast(Self.clientSuffix.count)
        let types = info["CFBundleURLTypes"] as? [[String: Any]] ?? []
        guard types.contains(where: { ($0["CFBundleURLSchemes"] as? [String])?.contains(scheme) == true })
        else { return nil }
        self.clientID = clientID
        apiBaseURL = url
    }
}
