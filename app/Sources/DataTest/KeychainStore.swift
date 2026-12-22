import Foundation
import Security

/// Keeps the entry in the Keychain, on this device only.
struct KeychainStore: EntryStore {
    struct Failure: LocalizedError {
        let status: OSStatus

        var errorDescription: String? {
            let message = SecCopyErrorMessageString(status, nil) as String? ?? "Keychain error"
            return "\(message) (\(status))"
        }
    }

    private var item: [CFString: Any] {
        [
            kSecClass: kSecClassGenericPassword,
            kSecAttrService: "data-test",
            kSecAttrAccount: "entry",
        ]
    }

    func load() throws -> SavedEntry? {
        var query = item
        query[kSecReturnData] = true
        var result: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        if status == errSecItemNotFound { return nil }
        guard status == errSecSuccess, let data = result as? Data else {
            throw Failure(status: status)
        }
        return try JSONDecoder().decode(SavedEntry.self, from: data)
    }

    func save(_ entry: SavedEntry) throws {
        let attributes: [CFString: Any] = [
            kSecValueData: try JSONEncoder().encode(entry),
            kSecAttrAccessible: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly,
        ]
        var status = SecItemUpdate(item as CFDictionary, attributes as CFDictionary)
        if status == errSecItemNotFound {
            let new = item.merging(attributes) { _, added in added }
            status = SecItemAdd(new as CFDictionary, nil)
        }
        guard status == errSecSuccess else { throw Failure(status: status) }
    }
}
