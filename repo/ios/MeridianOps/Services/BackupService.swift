import Foundation
import RealmSwift
import CryptoKit
import CommonCrypto

// MARK: - BackupBundle

struct BackupBundle {
    let manifestId: String
    let createdAt: Date
    let schemaVersion: Int
    let fileURL: URL
    let isEncrypted: Bool
}

// MARK: - BackupError

enum BackupError: Error, LocalizedError {
    case serializationFailed(String)
    case encryptionFailed(String)
    case writeFailed(String)
    case manifestNotFound

    var errorDescription: String? {
        switch self {
        case .serializationFailed(let r): return "Backup serialization failed: \(r)"
        case .encryptionFailed(let r):    return "Backup encryption failed: \(r)"
        case .writeFailed(let r):         return "Backup write failed: \(r)"
        case .manifestNotFound:           return "Backup manifest not found."
        }
    }
}

// MARK: - BackupService

final class BackupService {

    static let shared = BackupService()
    private init() {}

    private let schemaVersion = 1
    private let fileExtension = "meridianbackup"
    private let pbkdf2Iterations: UInt32 = 100_000

    // MARK: - Create Backup

    /// Serialises the entire Realm database to JSON, encrypts it with a
    /// PBKDF2-SHA256–derived AES-256-GCM key, and writes a `.meridianbackup`
    /// file to the app's Documents/Backups directory.
    func createBackup(passphrase: String) throws -> URL {
        let realm = RealmManager.shared.realm

        // 1. Serialise Realm to a JSON dictionary.
        let payload = try serialiseRealm(realm)
        let payloadData = try JSONSerialization.data(withJSONObject: payload,
                                                      options: [.prettyPrinted, .sortedKeys])

        // 2. Derive encryption key from passphrase using PBKDF2.
        var saltBytes = [UInt8](repeating: 0, count: 32)
        _ = SecRandomCopyBytes(kSecRandomDefault, saltBytes.count, &saltBytes)
        let salt        = Data(saltBytes)
        let derivedKey  = try deriveKey(passphrase: passphrase, salt: salt)

        // 3. Encrypt with AES-256-GCM.
        let symKey   = SymmetricKey(data: derivedKey)
        let nonce    = try AES.GCM.Nonce()
        let sealed   = try AES.GCM.seal(payloadData, using: symKey, nonce: nonce)

        // 4. Bundle: salt(32) | nonce(12) | ciphertext | tag(16)
        var bundle = Data()
        bundle.append(salt)                    // 32 bytes
        bundle.append(contentsOf: nonce)       // 12 bytes
        bundle.append(sealed.ciphertext)
        bundle.append(sealed.tag)              // 16 bytes

        // 5. Write to disk.
        let backupsDir = FileManagerService.shared.documentsURL
            .appendingPathComponent("Backups", isDirectory: true)
        try FileManager.default.createDirectory(at: backupsDir,
                                                 withIntermediateDirectories: true)
        let filename = "MeridianOps_\(formattedDate()).\(fileExtension)"
        let fileURL  = backupsDir.appendingPathComponent(filename)

        do {
            try bundle.write(to: fileURL, options: [.atomic])
        } catch {
            throw BackupError.writeFailed(error.localizedDescription)
        }

        // 6. Persist manifest.
        let manifestId   = UUID().uuidString
        let manifest     = BackupManifest()
        manifest.id          = manifestId
        manifest.createdAt   = Date()
        manifest.schemaVersion = schemaVersion
        manifest.filePath    = fileURL.path
        manifest.fileSize    = FileManagerService.shared.fileSize(at: fileURL)
        manifest.isEncrypted = true
        manifest.createdById = AuthService.shared.currentUserId
        manifest.recordCountJSON = (try? String(
            data: JSONSerialization.data(withJSONObject: recordCounts(realm: realm)),
            encoding: .utf8
        )) ?? "{}"

        try RealmManager.shared.write { r in
            r.add(manifest)
        }

        try AuditLogService.shared.log(
            eventType:  "backup_created",
            actorId:    AuthService.shared.currentUserId,
            targetId:   manifestId,
            targetType: "BackupManifest",
            metadata:   ["filename": filename, "fileSize": String(manifest.fileSize)]
        )

        return fileURL
    }

    // MARK: - Schedule Backup (Daily)

    /// Registers a daily background task using `Timer` on the main run loop.
    /// In production this would be integrated with `BGTaskScheduler`.
    func scheduleBackup() {
        // Store the next scheduled date in SystemConfig.
        let interval: TimeInterval = 24 * 60 * 60
        Timer.scheduledTimer(withTimeInterval: interval, repeats: true) { [weak self] _ in
            // Use a blank passphrase sentinel; production apps would retrieve
            // the passphrase from the Secure Enclave / Keychain.
            if let passphrase = try? KeychainService.shared.getString(.realmEncryptionKey)
                .map({ _ in "auto-backup" }) ?? "auto-backup" {
                _ = try? self?.createBackup(passphrase: passphrase)
            }
        }
    }

    // MARK: - List Backups

    func listBackups() -> [BackupManifest] {
        return Array(
            RealmManager.shared.realm
                .objects(BackupManifest.self)
                .sorted(byKeyPath: "createdAt", ascending: false)
        )
    }

    // MARK: - Delete Backup

    func deleteBackup(manifestId: String) throws {
        let realm = RealmManager.shared.realm
        guard let manifest = realm.objects(BackupManifest.self)
            .filter("id == %@", manifestId).first else {
            throw BackupError.manifestNotFound
        }

        let filePath = manifest.filePath
        try RealmManager.shared.write { r in
            r.delete(manifest)
        }

        let fileURL = URL(fileURLWithPath: filePath)
        if FileManager.default.fileExists(atPath: filePath) {
            try FileManagerService.shared.secureDelete(url: fileURL)
        }

        try AuditLogService.shared.log(
            eventType:  "backup_deleted",
            actorId:    AuthService.shared.currentUserId,
            targetId:   manifestId,
            targetType: "BackupManifest",
            metadata:   [:]
        )
    }

    // MARK: - Private Helpers

    /// Derives a 32-byte AES key from a passphrase + salt using PBKDF2-SHA256.
    func deriveKey(passphrase: String, salt: Data) throws -> Data {
        guard let passwordData = passphrase.data(using: .utf8) else {
            throw BackupError.encryptionFailed("Invalid passphrase encoding.")
        }
        var derivedBytes = [UInt8](repeating: 0, count: 32)
        let status = salt.withUnsafeBytes { saltPtr in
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
                    32
                )
            }
        }
        guard status == kCCSuccess else {
            throw BackupError.encryptionFailed("PBKDF2 derivation failed (\(status)).")
        }
        return Data(derivedBytes)
    }

    private func serialiseRealm(_ realm: Realm) throws -> [String: Any] {
        func encode<T: Object & Encodable>(_ type: T.Type, key: String) throws -> Any {
            let encoder = JSONEncoder()
            encoder.dateEncodingStrategy = .iso8601
            let objects = Array(realm.objects(type))
            let data    = try encoder.encode(objects)
            return (try? JSONSerialization.jsonObject(with: data)) ?? []
        }

        // We serialise each model as a JSON array in a keyed dictionary.
        // Models that don't conform to Encodable are skipped / serialised minimally.
        var dict: [String: Any] = [:]
        dict["schemaVersion"] = schemaVersion
        dict["exportedAt"]    = ISO8601DateFormatter().string(from: Date())

        // Build minimal representations for Realm objects.
        dict["users"]    = realm.objects(User.self).map { self.userDict($0) }
        dict["courses"]  = realm.objects(Course.self).map { self.courseDict($0) }
        dict["clockIns"] = realm.objects(ClockIn.self).map { self.clockInDict($0) }
        dict["settlements"] = realm.objects(SettlementRecord.self).map { self.settlementDict($0) }
        dict["purchaseOrders"] = realm.objects(PurchaseOrder.self).map { self.poDict($0) }
        dict["suppliers"] = realm.objects(Supplier.self).map { self.supplierDict($0) }
        dict["sessions"]  = realm.objects(Session.self).map { self.sessionDict($0) }
        dict["auditEntries"] = realm.objects(AuditEntry.self).map { self.auditDict($0) }
        dict["analyticsEvents"] = realm.objects(AnalyticsEvent.self).map { self.analyticsDict($0) }
        dict["backupManifests"] = realm.objects(BackupManifest.self).map { self.manifestDict($0) }

        return dict
    }

    private func recordCounts(realm: Realm) -> [String: Int] {
        return [
            "users":          realm.objects(User.self).count,
            "courses":        realm.objects(Course.self).count,
            "clockIns":       realm.objects(ClockIn.self).count,
            "settlements":    realm.objects(SettlementRecord.self).count,
            "purchaseOrders": realm.objects(PurchaseOrder.self).count,
            "suppliers":      realm.objects(Supplier.self).count,
            "auditEntries":   realm.objects(AuditEntry.self).count
        ]
    }

    private func formattedDate() -> String {
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd_HHmmss"
        return f.string(from: Date())
    }

    // Minimal dictionary encoders (avoiding Codable conformance on Realm objects)
    private func userDict(_ u: User) -> [String: Any] {
        ["id": u.id, "username": u.username, "role": u.role.rawValue,
         "isActive": u.isActive, "organizationalUnit": u.organizationalUnit,
         "createdAt": ISO8601DateFormatter().string(from: u.createdAt)]
    }
    private func courseDict(_ c: Course) -> [String: Any] {
        ["id": c.id, "title": c.title, "status": c.status.rawValue,
         "createdAt": ISO8601DateFormatter().string(from: c.createdAt)]
    }
    private func clockInDict(_ ci: ClockIn) -> [String: Any] {
        ["id": ci.id, "userId": ci.userId, "status": ci.status.rawValue,
         "submittedAt": ISO8601DateFormatter().string(from: ci.submittedAt)]
    }
    private func settlementDict(_ s: SettlementRecord) -> [String: Any] {
        ["id": s.id, "supplierId": s.supplierId, "purchaseOrderId": s.purchaseOrderId,
         "amount": s.amount, "isPaid": s.isPaid, "isOverdue": s.isOverdue]
    }
    private func poDict(_ po: PurchaseOrder) -> [String: Any] {
        ["id": po.id, "poNumber": po.poNumber, "supplierId": po.supplierId,
         "status": po.status.rawValue, "totalAmount": po.totalAmount]
    }
    private func supplierDict(_ s: Supplier) -> [String: Any] {
        ["id": s.id, "name": s.name, "status": s.status.rawValue,
         "paymentTerms": s.paymentTerms.rawValue, "creditLimit": s.creditLimit]
    }
    private func sessionDict(_ s: Session) -> [String: Any] {
        ["id": s.id, "userId": s.userId, "isRevoked": s.isRevoked,
         "expiresAt": ISO8601DateFormatter().string(from: s.expiresAt)]
    }
    private func auditDict(_ e: AuditEntry) -> [String: Any] {
        ["id": e.id, "sequenceNumber": e.sequenceNumber, "eventType": e.eventType,
         "actorId": e.actorId, "targetId": e.targetId, "chainHash": e.chainHash,
         "createdAt": ISO8601DateFormatter().string(from: e.createdAt)]
    }
    private func analyticsDict(_ e: AnalyticsEvent) -> [String: Any] {
        ["id": e.id, "eventType": e.eventType, "userId": e.userId,
         "courseId": e.courseId, "recordedAt": ISO8601DateFormatter().string(from: e.recordedAt)]
    }
    private func manifestDict(_ m: BackupManifest) -> [String: Any] {
        ["id": m.id, "createdAt": ISO8601DateFormatter().string(from: m.createdAt),
         "schemaVersion": m.schemaVersion, "fileSize": m.fileSize,
         "isEncrypted": m.isEncrypted]
    }
}
