import Foundation
import HeartsCore
import Security

/// The session token in the Keychain, on this device only.
struct KeychainSessionTokenStore: SessionTokenStore {
    struct Failure: LocalizedError, CustomNSError {
        let status: OSStatus

        var errorCode: Int { Int(status) }
        var errorDescription: String? { "The sign-in cannot be saved on this phone (Keychain \(status))." }
    }

    // No access group: the app works under the bundle ID that the signing tool gives it.
    private var item: [CFString: Any] {
        [
            kSecClass: kSecClassGenericPassword,
            kSecAttrService: "session",
            kSecAttrAccount: "token",
        ]
    }

    func load() throws -> String? {
        var query = item
        query[kSecReturnData] = true
        var result: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        if status == errSecItemNotFound { return nil }
        guard status == errSecSuccess, let data = result as? Data else {
            throw Failure(status: status)
        }
        return String(decoding: data, as: UTF8.self)
    }

    func save(_ token: String) throws {
        let attributes: [CFString: Any] = [
            kSecValueData: Data(token.utf8),
            kSecAttrAccessible: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly,
        ]
        var status = SecItemUpdate(item as CFDictionary, attributes as CFDictionary)
        if status == errSecItemNotFound {
            let new = item.merging(attributes) { _, added in added }
            status = SecItemAdd(new as CFDictionary, nil)
        }
        guard status == errSecSuccess else { throw Failure(status: status) }
    }

    func delete() throws {
        let status = SecItemDelete(item as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else {
            throw Failure(status: status)
        }
    }
}
