import Foundation
import CryptoKit

// MARK: - Crypto Errors

enum CryptoError: Error, LocalizedError {
    case keyGenerationFailed
    case encryptionFailed(String)
    case decryptionFailed(String)
    case invalidBase64
    case invalidCiphertextFormat

    var errorDescription: String? {
        switch self {
        case .keyGenerationFailed:
            return "Failed to generate cryptographic key."
        case .encryptionFailed(let msg):
            return "Encryption failed: \(msg)"
        case .decryptionFailed(let msg):
            return "Decryption failed: \(msg)"
        case .invalidBase64:
            return "Input is not valid Base64."
        case .invalidCiphertextFormat:
            return "Ciphertext format is invalid (expected nonce+ciphertext)."
        }
    }
}

// MARK: - CryptoService

final class CryptoService {
    static let shared = CryptoService()
    private init() {}

    // AES-GCM nonce size is 12 bytes.
    private let nonceSize = 12

    // MARK: - Field Encryption Key

    /// Returns the stored field encryption key, creating and persisting one if absent.
    private func fieldEncryptionKey() throws -> SymmetricKey {
        let keychain = KeychainService.shared

        if let data = try keychain.get(.fieldEncryptionKey), data.count == 32 {
            return SymmetricKey(data: data)
        }

        // Generate a fresh 256-bit key.
        let newKey = SymmetricKey(size: .bits256)
        let keyData = newKey.withUnsafeBytes { Data($0) }
        try keychain.set(keyData, for: .fieldEncryptionKey)
        return newKey
    }

    // MARK: - Encrypt / Decrypt

    /// Encrypts a plaintext string using AES-256-GCM.
    /// Output format: Base64( 12-byte-nonce || ciphertext || 16-byte-tag )
    func encrypt(_ plaintext: String) throws -> String {
        guard let plaintextData = plaintext.data(using: .utf8) else {
            throw CryptoError.encryptionFailed("Plaintext is not valid UTF-8.")
        }

        let key = try fieldEncryptionKey()
        let nonce = try AES.GCM.Nonce()

        let sealedBox: AES.GCM.SealedBox
        do {
            sealedBox = try AES.GCM.seal(plaintextData, using: key, nonce: nonce)
        } catch {
            throw CryptoError.encryptionFailed(error.localizedDescription)
        }

        // Combine nonce + ciphertext + tag into a single blob.
        var combined = Data()
        combined.append(contentsOf: nonce)           // 12 bytes
        combined.append(sealedBox.ciphertext)        // variable
        combined.append(sealedBox.tag)               // 16 bytes
        return combined.base64EncodedString()
    }

    /// Decrypts a Base64-encoded string produced by `encrypt(_:)`.
    func decrypt(_ ciphertext: String) throws -> String {
        guard let combined = Data(base64Encoded: ciphertext) else {
            throw CryptoError.invalidBase64
        }

        // Minimum length: 12 (nonce) + 1 (ciphertext byte) + 16 (tag) = 29
        guard combined.count > nonceSize + 16 else {
            throw CryptoError.invalidCiphertextFormat
        }

        let nonceData       = combined.prefix(nonceSize)
        let tagData         = combined.suffix(16)
        let ciphertextData  = combined[nonceSize ..< combined.count - 16]

        let key = try fieldEncryptionKey()

        let nonce: AES.GCM.Nonce
        do {
            nonce = try AES.GCM.Nonce(data: nonceData)
        } catch {
            throw CryptoError.decryptionFailed("Invalid nonce: \(error.localizedDescription)")
        }

        let sealedBox: AES.GCM.SealedBox
        do {
            sealedBox = try AES.GCM.SealedBox(nonce: nonce,
                                               ciphertext: ciphertextData,
                                               tag: tagData)
        } catch {
            throw CryptoError.decryptionFailed("Could not reconstruct sealed box: \(error.localizedDescription)")
        }

        let plainData: Data
        do {
            plainData = try AES.GCM.open(sealedBox, using: key)
        } catch {
            throw CryptoError.decryptionFailed(error.localizedDescription)
        }

        guard let plaintext = String(data: plainData, encoding: .utf8) else {
            throw CryptoError.decryptionFailed("Decrypted data is not valid UTF-8.")
        }
        return plaintext
    }

    // MARK: - Realm Key Generation

    /// Generates 64 cryptographically random bytes suitable for Realm encryption.
    static func generateRealmKey() -> Data {
        var bytes = [UInt8](repeating: 0, count: 64)
        let result = SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes)
        precondition(result == errSecSuccess, "SecRandomCopyBytes failed")
        return Data(bytes)
    }

    // MARK: - SHA-256

    /// Returns the SHA-256 digest of `data` as a lowercase hex string.
    static func sha256(_ data: Data) -> String {
        let digest = SHA256.hash(data: data)
        return digest.compactMap { String(format: "%02x", $0) }.joined()
    }

    /// Returns the SHA-256 digest of a UTF-8 encoded string as a lowercase hex string.
    static func sha256(_ string: String) -> String {
        let data = Data(string.utf8)
        return sha256(data)
    }
}
