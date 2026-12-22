import Foundation

/// The provisioning profile that signing puts in the app. The app stops opening when it expires.
public struct ProvisioningProfile: Equatable, Sendable {
    public let expirationDate: Date

    /// - Parameter data: The profile file: a property list inside a binary signature.
    public init?(data: Data) {
        guard let first = data.range(of: Data("<?xml".utf8)),
            let last = data.range(
                of: Data("</plist>".utf8), in: first.upperBound..<data.endIndex),
            let list = try? PropertyListSerialization.propertyList(
                from: data.subdata(in: first.lowerBound..<last.upperBound), format: nil),
            let date = (list as? [String: Any])?["ExpirationDate"] as? Date
        else { return nil }
        expirationDate = date
    }
}
