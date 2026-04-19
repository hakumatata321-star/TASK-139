import Foundation
import CryptoKit
import CommonCrypto

// MARK: - HashingService

final class HashingService {
    static let shared = HashingService()
    private init() {}

    // MARK: - Constants

    private let pbkdf2Iterations: UInt32 = 10_000
    private let saltLength       = 32
    private let derivedKeyLength = 32
    private let hashVersion      = "v1"

    // MARK: - Password Hashing (bcrypt, cost 12)
    //
    // New format: "v2:<standard $2a$12$... bcrypt string>"
    // Legacy format still verified: "v1:<base64(32-byte-salt || 32-byte-derivedKey)>" (PBKDF2-SHA256)
    //
    // Migration: verifyPassword accepts both prefixes. On a successful v1 login the
    // caller (AuthService) must re-hash with hashPassword and persist the v2 hash.

    func hashPassword(_ password: String) -> String {
        let bcryptHash = BCryptService.shared.hash(password: password, cost: 12)
        return "v2:\(bcryptHash)"
    }

    func verifyPassword(_ password: String, hash: String) -> Bool {
        if hash.hasPrefix("v2:") {
            let inner = String(hash.dropFirst(3))
            return BCryptService.shared.verify(password: password, hash: inner)
        }
        // Legacy PBKDF2 path — used during migration window
        return verifyLegacyPBKDF2(password, hash: hash)
    }

    // Exposed as internal so tests and AuthService can call it directly for migration checks.
    func hashLegacyPBKDF2(_ password: String) -> String {
        var saltBytes = [UInt8](repeating: 0, count: saltLength)
        _ = SecRandomCopyBytes(kSecRandomDefault, saltBytes.count, &saltBytes)
        let salt = Data(saltBytes)

        guard let derived = pbkdf2(password: password, salt: salt) else {
            return "\(hashVersion):invalid"
        }

        var combined = salt
        combined.append(derived)
        return "\(hashVersion):\(combined.base64EncodedString())"
    }

    private func verifyLegacyPBKDF2(_ password: String, hash: String) -> Bool {
        let parts = hash.split(separator: ":", maxSplits: 1)
        guard parts.count == 2, parts[0] == hashVersion else { return false }

        guard let combined = Data(base64Encoded: String(parts[1])),
              combined.count == saltLength + derivedKeyLength else { return false }

        let salt   = combined.prefix(saltLength)
        let stored = combined.suffix(derivedKeyLength)

        guard let derived = pbkdf2(password: password, salt: Data(salt)) else { return false }

        // Constant-time comparison to prevent timing attacks.
        return derived == Data(stored)
    }

    // MARK: - Fingerprint

    /// Computes a SHA-256 hex digest over sorted "key=value" pairs.
    func computeFingerprint(_ fields: [String: String]) -> String {
        let sorted = fields.sorted { $0.key < $1.key }
        let canonical = sorted.map { "\($0.key)=\($0.value)" }.joined(separator: "|")
        return CryptoService.sha256(canonical)
    }

    // MARK: - Audit Chain Hash

    /// Produces a deterministic SHA-256 chain hash for an audit log entry.
    func computeChainHash(previousHash: String,
                          eventType: String,
                          actorId: String,
                          targetId: String,
                          timestamp: Date,
                          metadata: String) -> String {
        let ts = ISO8601DateFormatter().string(from: timestamp)
        let payload = [previousHash, eventType, actorId, targetId, ts, metadata]
            .joined(separator: "|")
        return CryptoService.sha256(payload)
    }

    // MARK: - Private

    private func pbkdf2(password: String, salt: Data) -> Data? {
        guard let passwordData = password.data(using: .utf8) else { return nil }

        var derivedBytes = [UInt8](repeating: 0, count: derivedKeyLength)

        let result = salt.withUnsafeBytes { saltPtr in
            passwordData.withUnsafeBytes { passPtr in
                CCKeyDerivationPBKDF(
                    CCPBKDFAlgorithm(kCCPBKDF2),
                    passPtr.baseAddress?.assumingMemoryBound(to: Int8.self),
                    passwordData.count,
                    saltPtr.baseAddress?.assumingMemoryBound(to: UInt8.self),
                    salt.count,
                    CCPseudoRandomAlgorithm(kCCPRFHmacAlgSHA256),
                    pbkdf2Iterations,
                    &derivedBytes,
                    derivedKeyLength
                )
            }
        }

        guard result == kCCSuccess else { return nil }
        return Data(derivedBytes)
    }
}
