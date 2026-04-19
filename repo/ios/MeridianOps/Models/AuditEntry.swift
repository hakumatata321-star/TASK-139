import Foundation
import RealmSwift

class AuditEntry: Object {
    @Persisted(primaryKey: true) var id: String = UUID().uuidString
    @Persisted var sequenceNumber: Int = 0
    @Persisted var eventType: String = ""
    @Persisted var actorId: String = ""
    @Persisted var targetId: String = ""
    @Persisted var targetType: String = ""
    @Persisted var metadataJSON: String = "{}"
    @Persisted var chainHash: String = ""
    @Persisted var previousHash: String = ""
    @Persisted var createdAt: Date = Date()
    // Unified tag fields — consistent with User, Course, Supplier, etc.
    @Persisted var tagSite: String = ""
    @Persisted var tagDepartment: String = ""
    @Persisted var tagConfidentiality: String = ""
    @Persisted var tagRetentionClass: String = "Operational"
    // Set to true when GDPR anonymisation has mutated actorId/targetId in place.
    // verifyChainIntegrity skips hash recomputation for anonymised entries.
    @Persisted var isAnonymised: Bool = false
    // No deletion allowed - read/export only
}
