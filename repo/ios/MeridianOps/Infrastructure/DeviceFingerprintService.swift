import Foundation
import UIKit

// MARK: - DeviceFingerprintService

final class DeviceFingerprintService {
    static let shared = DeviceFingerprintService()
    private init() {}

    // MARK: - Public API

    /// Returns the stored fingerprint if one exists; otherwise computes, persists, and returns it.
    func getOrCreateFingerprint() -> String {
        if let stored = try? KeychainService.shared.getString(.deviceFingerprint),
           !stored.isEmpty {
            return stored
        }

        let fingerprint = currentFingerprint()
        try? KeychainService.shared.setString(fingerprint, for: .deviceFingerprint)
        return fingerprint
    }

    /// Returns `true` when the fingerprint computed right now matches the stored value.
    func verifyFingerprint() -> Bool {
        guard let stored = try? KeychainService.shared.getString(.deviceFingerprint) else {
            return false
        }
        return currentFingerprint() == stored
    }

    /// Computes the fingerprint from live device attributes without touching the Keychain.
    func currentFingerprint() -> String {
        let device = UIDevice.current
        let components: [String] = [
            device.identifierForVendor?.uuidString ?? "unknown-idfv",
            device.model,
            device.systemVersion,
            device.systemName
        ]
        let raw = components.joined(separator: "|")
        return CryptoService.sha256(raw)
    }
}
