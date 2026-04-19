import Foundation
import RealmSwift

// MARK: - DataDeletionError

enum DataDeletionError: Error, LocalizedError {
    case userNotFound
    case retentionPurgePartialFailure(String)

    var errorDescription: String? {
        switch self {
        case .userNotFound:
            return "User not found for deletion."
        case .retentionPurgePartialFailure(let msg):
            return "Retention purge encountered errors: \(msg)"
        }
    }
}

// MARK: - DataDeletionService

final class DataDeletionService {

    static let shared = DataDeletionService()
    private init() {}

    // MARK: - GDPR "Delete My Data"

    /// Wipes all personally identifiable records tied to `userId`.
    /// Audit log entries are anonymised (actor / target replaced with "DELETED_USER")
    /// rather than deleted to preserve the integrity chain.
    func deleteUserData(userId: String) throws {
        let realm = RealmManager.shared.realm

        guard let user = realm.objects(User.self).filter("id == %@", userId).first else {
            throw DataDeletionError.userNotFound
        }

        // 1. Purge files associated with the user.
        try purgeUserFiles(userId: userId)

        // 2. Anonymise audit entries.
        try anonymizeAuditEntries(userId: userId)

        // 3. Revoke sessions.
        let sessions = realm.objects(Session.self).filter("userId == %@", userId)
        try RealmManager.shared.write { _ in
            for s in sessions { s.isRevoked = true }
        }

        // 4. Delete analytics events.
        let analyticsEvents = realm.objects(AnalyticsEvent.self).filter("userId == %@", userId)
        try RealmManager.shared.write { realm in
            realm.delete(analyticsEvents)
        }

        // 5. Delete resource progress.
        let progress = realm.objects(ResourceProgress.self).filter("userId == %@", userId)
        try RealmManager.shared.write { realm in
            realm.delete(progress)
        }

        // 6. Delete clock-ins.
        let clockIns = realm.objects(ClockIn.self).filter("userId == %@", userId)
        try RealmManager.shared.write { realm in
            realm.delete(clockIns)
        }

        // 7. Wipe PII on the User object then delete it.
        try RealmManager.shared.write { realm in
            user.username             = "DELETED_USER_\(userId.prefix(8))"
            user.passwordHash         = ""
            user.deviceFingerprint    = ""
            user.tagSite              = ""
            user.tagDepartment        = ""
            user.consentAcceptedAt    = nil
            realm.delete(user.securityQuestions)
            realm.delete(user)
        }

        // 8. Write final audit entry noting the deletion (actor = system).
        try AuditLogService.shared.log(
            eventType:  "gdpr_user_data_deleted",
            actorId:    "SYSTEM",
            targetId:   userId,
            targetType: "User",
            metadata:   ["deletedAt": ISO8601DateFormatter().string(from: Date())]
        )
    }

    // MARK: - Anonymise Audit Entries

    private func anonymizeAuditEntries(userId: String) throws {
        // AuditEntry is append-only, so we must mark references anonymised inline.
        // We scan for entries where actorId or targetId match and replace them
        // in-place — the chain hash is intentionally NOT recomputed so that any
        // future chain verifier can detect the anonymisation event.
        let realm   = RealmManager.shared.realm
        let asActor = realm.objects(AuditEntry.self).filter("actorId == %@", userId)
        let asTarget = realm.objects(AuditEntry.self).filter("targetId == %@", userId)

        try RealmManager.shared.write { _ in
            for entry in asActor  {
                entry.actorId       = "DELETED_USER"
                entry.isAnonymised  = true
            }
            for entry in asTarget {
                entry.targetId      = "DELETED_USER"
                entry.isAnonymised  = true
            }
        }

        try AuditLogService.shared.log(
            eventType:  "gdpr_audit_entries_anonymised",
            actorId:    "SYSTEM",
            targetId:   userId,
            targetType: "User",
            metadata:   ["anonymisedAt": ISO8601DateFormatter().string(from: Date())]
        )
    }

    // MARK: - Purge User Files

    private func purgeUserFiles(userId: String) throws {
        let fileService = FileManagerService.shared
        // User-scoped files are stored in Documents/Users/<userId>/
        let userDir = fileService.documentsURL
            .appendingPathComponent("Users")
            .appendingPathComponent(userId)

        guard FileManager.default.fileExists(atPath: userDir.path) else { return }

        // Securely delete every file individually before removing the directory.
        if let enumerator = FileManager.default.enumerator(
            at: userDir,
            includingPropertiesForKeys: [.isRegularFileKey],
            options: [.skipsHiddenFiles]
        ) {
            for case let fileURL as URL in enumerator {
                let resourceValues = try? fileURL.resourceValues(forKeys: [.isRegularFileKey])
                if resourceValues?.isRegularFile == true {
                    try fileService.secureDelete(url: fileURL)
                }
            }
        }

        try FileManager.default.removeItem(at: userDir)
    }

    // MARK: - Retention-Based Purge

    /// Deletes Operational records older than 365 days and Regulated records
    /// older than 7 years (2555 days). Returns a tuple with counts deleted.
    func runRetentionPurge() throws -> (operational: Int, regulated: Int) {
        let realm    = RealmManager.shared.realm
        let calendar = Calendar.current
        let now      = Date()

        guard let operationalCutoff = calendar.date(byAdding: .day, value: -365,  to: now),
              let regulatedCutoff  = calendar.date(byAdding: .day, value: -2555, to: now) else {
            return (0, 0)
        }

        // Analytics events — Operational
        let oldEvents = realm.objects(AnalyticsEvent.self)
            .filter("tagRetentionClass == 'Operational' AND recordedAt < %@", operationalCutoff)
        let operationalCount = oldEvents.count

        // Clock-ins — Operational
        let oldClockIns = realm.objects(ClockIn.self)
            .filter("tagRetentionClass == 'Operational' AND submittedAt < %@", operationalCutoff)
        let operationalClockInCount = oldClockIns.count

        try RealmManager.shared.write { realm in
            realm.delete(oldEvents)
            realm.delete(oldClockIns)
        }

        // Settlement records — Regulated
        let oldSettlements = realm.objects(SettlementRecord.self)
            .filter("tagRetentionClass == 'Regulated' AND createdAt < %@", regulatedCutoff)
        let regulatedCount = oldSettlements.count

        // Purchase orders — Regulated
        let oldPOs = realm.objects(PurchaseOrder.self)
            .filter("tagRetentionClass == 'Regulated' AND createdAt < %@", regulatedCutoff)
        let regulatedPOCount = oldPOs.count

        try RealmManager.shared.write { realm in
            realm.delete(oldSettlements)
            realm.delete(oldPOs)
        }

        let totalOperational = operationalCount + operationalClockInCount
        let totalRegulated   = regulatedCount + regulatedPOCount

        try AuditLogService.shared.log(
            eventType:  "retention_purge_completed",
            actorId:    "SYSTEM",
            targetId:   "SYSTEM",
            targetType: "RetentionPurge",
            metadata:   ["operational": String(totalOperational),
                         "regulated": String(totalRegulated),
                         "ranAt": ISO8601DateFormatter().string(from: now)]
        )

        return (operational: totalOperational, regulated: totalRegulated)
    }
}
