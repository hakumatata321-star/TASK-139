import Foundation
import Security

// MARK: - Keychain Key Enumeration

enum KeychainKey: String {
    case realmEncryptionKey    = "com.meridianops.realm.key"
    case deviceFingerprint     = "com.meridianops.device.fingerprint"
    case biometricEnrollment   = "com.meridianops.biometric.enrolled"
    case stepUpToken           = "com.meridianops.stepup.token"
    case fieldEncryptionKey    = "com.meridianops.field.encryption.key"
}

// MARK: - Keychain Errors

enum KeychainError: Error, LocalizedError {
    case itemNotFound
    case duplicateItem
    case invalidData
    case unexpectedStatus(OSStatus)

    var errorDescription: String? {
        switch self {
        case .itemNotFound:
            return "Keychain item not found."
        case .duplicateItem:
            return "A duplicate Keychain item already exists."
        case .invalidData:
            return "The Keychain data is invalid."
        case .unexpectedStatus(let status):
            return "Unexpected Keychain OSStatus: \(status)."
        }
    }
}

// MARK: - KeychainService

final class KeychainService {
    static let shared = KeychainService()
    private init() {}

    // MARK: Data

    func set(_ data: Data, for key: KeychainKey) throws {
        let query = baseQuery(for: key)

        // Try to update an existing item first.
        let updateAttributes: [CFString: Any] = [
            kSecValueData: data
        ]
        let updateStatus = SecItemUpdate(query as CFDictionary, updateAttributes as CFDictionary)

        if updateStatus == errSecItemNotFound {
            // Item doesn't exist yet – add it.
            var addQuery = query
            addQuery[kSecValueData as String] = data
            let addStatus = SecItemAdd(addQuery as CFDictionary, nil)
            guard addStatus == errSecSuccess else {
                throw KeychainError.unexpectedStatus(addStatus)
            }
        } else if updateStatus != errSecSuccess {
            throw KeychainError.unexpectedStatus(updateStatus)
        }
    }

    func get(_ key: KeychainKey) throws -> Data? {
        var query = baseQuery(for: key)
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne

        var result: AnyObject?
        let status = SecItemCopyMatching(query as CFDictionary, &result)

        switch status {
        case errSecSuccess:
            guard let data = result as? Data else {
                throw KeychainError.invalidData
            }
            return data
        case errSecItemNotFound:
            return nil
        default:
            throw KeychainError.unexpectedStatus(status)
        }
    }

    func delete(_ key: KeychainKey) throws {
        let query = baseQuery(for: key)
        let status = SecItemDelete(query as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else {
            throw KeychainError.unexpectedStatus(status)
        }
    }

    // MARK: String Convenience

    func setString(_ string: String, for key: KeychainKey) throws {
        guard let data = string.data(using: .utf8) else {
            throw KeychainError.invalidData
        }
        try set(data, for: key)
    }

    func getString(_ key: KeychainKey) throws -> String? {
        guard let data = try get(key) else { return nil }
        guard let string = String(data: data, encoding: .utf8) else {
            throw KeychainError.invalidData
        }
        return string
    }

    // MARK: Private

    private func baseQuery(for key: KeychainKey) -> [String: Any] {
        return [
            kSecClass as String:               kSecClassGenericPassword,
            kSecAttrAccount as String:         key.rawValue,
            kSecAttrService as String:         "com.meridianops",
            kSecAttrAccessible as String:      kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        ]
    }
}
