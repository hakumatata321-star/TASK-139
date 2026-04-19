import Foundation
import RealmSwift
import CryptoKit

// MARK: - RestoreError

enum RestoreError: Error, LocalizedError {
    case fileNotFound
    case invalidFormat(String)
    case decryptionFailed(String)
    case schemaVersionMismatch(Int, Int)  // (found, expected)
    case importFailed(String)
    case manifestNotFound

    var errorDescription: String? {
        switch self {
        case .fileNotFound:
            return "Backup file not found."
        case .invalidFormat(let r):
            return "Invalid backup format: \(r)"
        case .decryptionFailed(let r):
            return "Decryption failed: \(r)"
        case .schemaVersionMismatch(let found, let expected):
            return "Schema version mismatch: backup is v\(found), app expects v\(expected)."
        case .importFailed(let r):
            return "Restore import failed: \(r)"
        case .manifestNotFound:
            return "No manifest record found for this backup."
        }
    }
}

// MARK: - RestoreService

final class RestoreService {

    static let shared = RestoreService()
    private init() {}

    private let expectedSchemaVersion = 1
    // Layout: salt(32) | nonce(12) | ciphertext... | tag(16)
    private let saltSize  = 32
    private let nonceSize = 12
    private let tagSize   = 16

    // MARK: - Restore

    /// Decrypts the backup file at `fileURL` using `passphrase`, validates the
    /// manifest, then atomically restores all data into Realm.
    func restore(from fileURL: URL, passphrase: String) throws {
        // 1. Read and decrypt.
        let payload = try decryptBundle(at: fileURL, passphrase: passphrase)

        // 2. Validate manifest / schema.
        _ = try parseAndValidateManifest(payload: payload)

        // 3. Atomically write all records into Realm.
        try importPayload(payload)

        // 4. Update manifest record with restore timestamp.
        let realm = RealmManager.shared.realm
        let fileName = fileURL.lastPathComponent
        if let manifest = realm.objects(BackupManifest.self)
            .filter("filePath ENDSWITH %@", fileName).first {
            try RealmManager.shared.write { _ in
                manifest.restoredAt = Date()
            }
        }

        try AuditLogService.shared.log(
            eventType:  "backup_restored",
            actorId:    AuthService.shared.currentUserId,
            targetId:   fileURL.lastPathComponent,
            targetType: "BackupFile",
            metadata:   ["restoredAt": ISO8601DateFormatter().string(from: Date())]
        )
    }

    // MARK: - Validate Without Restoring

    /// Decrypts and validates the backup without writing to Realm.
    /// Returns the `BackupManifest` record embedded in the backup payload.
    func validate(fileURL: URL, passphrase: String) throws -> BackupManifest {
        let payload  = try decryptBundle(at: fileURL, passphrase: passphrase)
        let manifest = try parseAndValidateManifest(payload: payload)
        return manifest
    }

    // MARK: - Private: Decryption

    private func decryptBundle(at fileURL: URL, passphrase: String) throws -> [String: Any] {
        guard FileManager.default.fileExists(atPath: fileURL.path) else {
            throw RestoreError.fileNotFound
        }

        let bundle: Data
        do {
            bundle = try Data(contentsOf: fileURL)
        } catch {
            throw RestoreError.invalidFormat("Cannot read file: \(error.localizedDescription)")
        }

        let minSize = saltSize + nonceSize + tagSize + 1
        guard bundle.count > minSize else {
            throw RestoreError.invalidFormat("File is too small to be a valid backup.")
        }

        let salt          = bundle.prefix(saltSize)
        let nonceData     = bundle[saltSize ..< saltSize + nonceSize]
        let tagData       = bundle.suffix(tagSize)
        let ciphertextData = bundle[saltSize + nonceSize ..< bundle.count - tagSize]

        // Derive key from passphrase + salt.
        let keyData: Data
        do {
            keyData = try BackupService.shared.deriveKey(passphrase: passphrase, salt: Data(salt))
        } catch {
            throw RestoreError.decryptionFailed("Key derivation failed: \(error.localizedDescription)")
        }

        let symKey = SymmetricKey(data: keyData)

        let nonce: AES.GCM.Nonce
        do {
            nonce = try AES.GCM.Nonce(data: Data(nonceData))
        } catch {
            throw RestoreError.decryptionFailed("Invalid nonce: \(error.localizedDescription)")
        }

        let sealedBox: AES.GCM.SealedBox
        do {
            sealedBox = try AES.GCM.SealedBox(nonce: nonce,
                                               ciphertext: Data(ciphertextData),
                                               tag: Data(tagData))
        } catch {
            throw RestoreError.decryptionFailed("Malformed sealed box: \(error.localizedDescription)")
        }

        let plainData: Data
        do {
            plainData = try AES.GCM.open(sealedBox, using: symKey)
        } catch {
            throw RestoreError.decryptionFailed("Wrong passphrase or corrupted backup.")
        }

        guard let json = try? JSONSerialization.jsonObject(with: plainData) as? [String: Any] else {
            throw RestoreError.invalidFormat("Payload is not valid JSON.")
        }

        return json
    }

    // MARK: - Private: Manifest Validation

    private func parseAndValidateManifest(payload: [String: Any]) throws -> BackupManifest {
        guard let schemaVersion = payload["schemaVersion"] as? Int else {
            throw RestoreError.invalidFormat("Missing 'schemaVersion' key.")
        }
        guard schemaVersion == expectedSchemaVersion else {
            throw RestoreError.schemaVersionMismatch(schemaVersion, expectedSchemaVersion)
        }

        // Build a transient BackupManifest from the embedded payload data.
        let manifest           = BackupManifest()
        manifest.schemaVersion = schemaVersion
        manifest.createdAt     = {
            guard let str = payload["exportedAt"] as? String else { return Date() }
            return ISO8601DateFormatter().date(from: str) ?? Date()
        }()
        manifest.isEncrypted   = true

        return manifest
    }

    // MARK: - Private: Import Payload

    private func importPayload(_ payload: [String: Any]) throws {
        let realm = RealmManager.shared.realm
        let fmt   = ISO8601DateFormatter()

        try RealmManager.shared.write { r in
            // Restore Suppliers
            if let suppliers = payload["suppliers"] as? [[String: Any]] {
                for dict in suppliers {
                    guard let id = dict["id"] as? String else { continue }
                    let obj    = r.object(ofType: Supplier.self, forPrimaryKey: id) ?? Supplier()
                    obj.id     = id
                    obj.name   = dict["name"] as? String ?? ""
                    obj.status = SupplierStatus(rawValue: dict["status"] as? String ?? "") ?? .active
                    obj.paymentTerms = PaymentTerms(rawValue: dict["paymentTerms"] as? String ?? "") ?? .net30
                    obj.creditLimit  = dict["creditLimit"] as? Double ?? 0
                    r.add(obj, update: .modified)
                }
            }

            // Restore Courses
            if let courses = payload["courses"] as? [[String: Any]] {
                for dict in courses {
                    guard let id = dict["id"] as? String else { continue }
                    let obj    = r.object(ofType: Course.self, forPrimaryKey: id) ?? Course()
                    obj.id     = id
                    obj.title  = dict["title"] as? String ?? ""
                    obj.status = CourseStatus(rawValue: dict["status"] as? String ?? "") ?? .draft
                    if let str = dict["createdAt"] as? String {
                        obj.createdAt = fmt.date(from: str) ?? Date()
                    }
                    r.add(obj, update: .modified)
                }
            }

            // Restore PurchaseOrders
            if let orders = payload["purchaseOrders"] as? [[String: Any]] {
                for dict in orders {
                    guard let id = dict["id"] as? String else { continue }
                    let obj           = r.object(ofType: PurchaseOrder.self, forPrimaryKey: id) ?? PurchaseOrder()
                    obj.id            = id
                    obj.poNumber      = dict["poNumber"] as? String ?? ""
                    obj.supplierId    = dict["supplierId"] as? String ?? ""
                    obj.status        = POStatus(rawValue: dict["status"] as? String ?? "") ?? .draft
                    obj.totalAmount   = dict["totalAmount"] as? Double ?? 0
                    r.add(obj, update: .modified)
                }
            }

            // Restore SettlementRecords
            if let settlements = payload["settlements"] as? [[String: Any]] {
                for dict in settlements {
                    guard let id = dict["id"] as? String else { continue }
                    let obj                = r.object(ofType: SettlementRecord.self, forPrimaryKey: id) ?? SettlementRecord()
                    obj.id                 = id
                    obj.supplierId         = dict["supplierId"] as? String ?? ""
                    obj.purchaseOrderId    = dict["purchaseOrderId"] as? String ?? ""
                    obj.amount             = dict["amount"] as? Double ?? 0
                    obj.isPaid             = dict["isPaid"] as? Bool ?? false
                    obj.isOverdue          = dict["isOverdue"] as? Bool ?? false
                    r.add(obj, update: .modified)
                }
            }

            // Restore AuditEntries (append-only — only add entries not yet in Realm)
            if let entries = payload["auditEntries"] as? [[String: Any]] {
                for dict in entries {
                    guard let id = dict["id"] as? String,
                          r.object(ofType: AuditEntry.self, forPrimaryKey: id) == nil else { continue }
                    let obj              = AuditEntry()
                    obj.id               = id
                    obj.sequenceNumber   = dict["sequenceNumber"] as? Int ?? 0
                    obj.eventType        = dict["eventType"] as? String ?? ""
                    obj.actorId          = dict["actorId"] as? String ?? ""
                    obj.targetId         = dict["targetId"] as? String ?? ""
                    obj.chainHash        = dict["chainHash"] as? String ?? ""
                    if let str = dict["createdAt"] as? String {
                        obj.createdAt = fmt.date(from: str) ?? Date()
                    }
                    r.add(obj, update: .error)
                }
            }
        }
    }
}
