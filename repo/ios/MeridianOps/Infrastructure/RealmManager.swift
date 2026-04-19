import Foundation
import RealmSwift

final class RealmManager {
    static let shared = RealmManager()

    private(set) var realm: Realm

    private init() {
        let key = RealmManager.fetchOrCreateEncryptionKey()
        var config = Realm.Configuration(
            encryptionKey: key,
            schemaVersion: 1,
            migrationBlock: { migration, oldSchemaVersion in
                if oldSchemaVersion < 1 {
                    // No property renames needed for v0 → v1; Realm handles new optional
                    // columns automatically.
                }
            }
        )
        config.fileURL = RealmManager.defaultRealmURL()

        do {
            realm = try Realm(configuration: config)
        } catch {
            fatalError("RealmManager: Unable to open encrypted Realm – \(error)")
        }
    }

    // MARK: - Atomic Write with Exponential-Backoff Retry

    func write(_ block: (Realm) throws -> Void) throws {
        let maxAttempts = 3
        var lastError: Error?

        for attempt in 0..<maxAttempts {
            do {
                try realm.write {
                    try block(realm)
                }
                return
            } catch {
                lastError = error
                if attempt < maxAttempts - 1 {
                    let delay = pow(2.0, Double(attempt)) * 0.1  // 0.1 s, 0.2 s
                    Thread.sleep(forTimeInterval: delay)
                }
            }
        }

        throw lastError!
    }

    // MARK: - Query Helper

    func objects<T: Object>(_ type: T.Type) -> Results<T> {
        return realm.objects(type)
    }

    // MARK: - Private Helpers

    private static func defaultRealmURL() -> URL {
        let directory = FileManager.default.urls(for: .applicationSupportDirectory,
                                                  in: .userDomainMask).first!
        try? FileManager.default.createDirectory(at: directory,
                                                  withIntermediateDirectories: true)
        return directory.appendingPathComponent("MeridianOps.realm")
    }

    /// Fetches an existing 64-byte Realm encryption key from the Keychain, or
    /// generates a fresh one and stores it.
    private static func fetchOrCreateEncryptionKey() -> Data {
        let service = KeychainService.shared
        if let existing = try? service.get(.realmEncryptionKey), existing.count == 64 {
            return existing
        }
        let newKey = CryptoService.generateRealmKey()
        try? service.set(newKey, for: .realmEncryptionKey)
        return newKey
    }
}
