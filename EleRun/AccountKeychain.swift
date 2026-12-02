import Foundation
import Security

struct AccountKeychain {
    private static let service = "app.rork.7j5j2p2uu7hr0fcg8wx53.cloud-account"

    private static var query: [String: Any] {
        [kSecClass as String: kSecClassGenericPassword,
         kSecAttrService as String: service, kSecAttrAccount as String: "session"]
    }
    static func read(account: String = "session") throws -> Data? {
        var q = query
        q[kSecAttrAccount as String] = account
        q[kSecReturnData as String] = true
        q[kSecMatchLimit as String] = kSecMatchLimitOne
        var item: CFTypeRef?
        let status = SecItemCopyMatching(q as CFDictionary, &item)
        if status == errSecItemNotFound { return nil }
        guard status == errSecSuccess else { throw BackupError.localStorage }
        return item as? Data
    }
    static func write(_ data: Data, account: String = "session") throws {
        var q = query
        q[kSecAttrAccount as String] = account
        let attributes: [String: Any] = [kSecValueData as String: data,
            kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly]
        var status = SecItemUpdate(q as CFDictionary, attributes as CFDictionary)
        if status == errSecItemNotFound {
            status = SecItemAdd(q.merging(attributes) { $1 } as CFDictionary, nil)
        }
        guard status == errSecSuccess else { throw BackupError.localStorage }
    }
    static func clear(account: String = "session") throws {
        var q = query
        q[kSecAttrAccount as String] = account
        let status = SecItemDelete(q as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else { throw BackupError.localStorage }
    }
}
