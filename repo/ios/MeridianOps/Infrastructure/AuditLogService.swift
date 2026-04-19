import Foundation
import RealmSwift

// MARK: - AuditLogService

final class AuditLogService {
    static let shared = AuditLogService()
    private init() {}

    // MARK: - Log Event

    /// Appends a new `AuditEntry` with a chain hash linking it to the previous entry.
    func log(eventType: String,
             actorId: String,
             targetId: String,
             targetType: String,
             metadata: [String: Any]) throws {
        let metaData = try JSONSerialization.data(withJSONObject: metadata)
        let metaJSON = String(data: metaData, encoding: .utf8) ?? "{}"

        let previous = lastChainHash()
        let seqNum   = nextSequenceNumber()

        let entry = AuditEntry()
        entry.id             = UUID().uuidString
        entry.sequenceNumber = seqNum
        entry.eventType      = eventType
        entry.actorId        = actorId
        entry.targetId       = targetId
        entry.targetType     = targetType
        entry.metadataJSON   = metaJSON
        entry.previousHash   = previous
        entry.createdAt      = Date()
        entry.chainHash      = HashingService.shared.computeChainHash(
            previousHash: previous,
            eventType: eventType,
            actorId: actorId,
            targetId: targetId,
            timestamp: entry.createdAt,
            metadata: metaJSON
        )

        try RealmManager.shared.write { realm in
            realm.add(entry)
        }
    }

    // MARK: - Chain Integrity Verification

    /// Walks all audit entries in sequence order and verifies each chain hash.
    /// - Returns: The `id` of the first broken entry, or `nil` if the chain is intact.
    func verifyChainIntegrity() -> String? {
        let entries = RealmManager.shared.objects(AuditEntry.self)
            .sorted(byKeyPath: "sequenceNumber", ascending: true)

        var previousHash = ""

        for entry in entries {
            if entry.isAnonymised {
                previousHash = entry.chainHash
                continue
            }

            let expected = HashingService.shared.computeChainHash(
                previousHash: previousHash,
                eventType: entry.eventType,
                actorId: entry.actorId,
                targetId: entry.targetId,
                timestamp: entry.createdAt,
                metadata: entry.metadataJSON
            )

            if entry.chainHash != expected {
                return entry.id
            }
            previousHash = entry.chainHash
        }

        return nil
    }

    // MARK: - Pruning

    /// Deletes audit entries older than 365 days.
    /// - Returns: The number of entries deleted.
    func pruneOldEntries() throws -> Int {
        let cutoff = Calendar.current.date(byAdding: .year, value: -1, to: Date()) ?? Date()
        let old    = RealmManager.shared.objects(AuditEntry.self)
            .filter("createdAt < %@", cutoff)
        let count  = old.count

        try RealmManager.shared.write { realm in
            realm.delete(old)
        }

        return count
    }

    // MARK: - CSV Export

    /// Exports audit log entries within the given date range as UTF-8 CSV data.
    func exportCSV(from startDate: Date?, to endDate: Date?) throws -> Data {
        var entries = RealmManager.shared.objects(AuditEntry.self)
            .sorted(byKeyPath: "sequenceNumber", ascending: true)

        var predicates: [NSPredicate] = []
        if let start = startDate {
            predicates.append(NSPredicate(format: "createdAt >= %@", start as NSDate))
        }
        if let end = endDate {
            predicates.append(NSPredicate(format: "createdAt <= %@", end as NSDate))
        }
        if !predicates.isEmpty {
            entries = entries.filter(NSCompoundPredicate(andPredicateWithSubpredicates: predicates))
        }

        let formatter = ISO8601DateFormatter()
        var lines: [String] = [
            "sequence,id,eventType,actorId,targetId,targetType,chainHash,previousHash,createdAt,metadata"
        ]

        for entry in entries {
            let row = [
                String(entry.sequenceNumber),
                csvEscape(entry.id),
                csvEscape(entry.eventType),
                csvEscape(entry.actorId),
                csvEscape(entry.targetId),
                csvEscape(entry.targetType),
                csvEscape(entry.chainHash),
                csvEscape(entry.previousHash),
                csvEscape(formatter.string(from: entry.createdAt)),
                csvEscape(entry.metadataJSON)
            ].joined(separator: ",")
            lines.append(row)
        }

        let csv = lines.joined(separator: "\n")
        guard let data = csv.data(using: .utf8) else {
            throw NSError(domain: "AuditLogService", code: 1,
                          userInfo: [NSLocalizedDescriptionKey: "CSV encoding failed"])
        }
        return data
    }

    // MARK: - Private Helpers

    private func lastChainHash() -> String {
        return RealmManager.shared.objects(AuditEntry.self)
            .sorted(byKeyPath: "sequenceNumber", ascending: false)
            .first?.chainHash ?? ""
    }

    private func nextSequenceNumber() -> Int {
        let last = RealmManager.shared.objects(AuditEntry.self)
            .sorted(byKeyPath: "sequenceNumber", ascending: false)
            .first?.sequenceNumber ?? -1
        return last + 1
    }

    /// Wraps a field in double-quotes and escapes internal double-quotes per RFC 4180.
    private func csvEscape(_ value: String) -> String {
        let escaped = value.replacingOccurrences(of: "\"", with: "\"\"")
        return "\"\(escaped)\""
    }
}
