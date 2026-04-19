import Foundation
import RealmSwift

enum ClockInStatus: String, PersistableEnum {
    case approved = "approved"
    case pending = "pending"   // High Risk, awaiting manager review
    case rejected = "rejected"
}

enum RiskLevel: String, PersistableEnum {
    case low = "low"
    case medium = "medium"
    case high = "high"
}

class ClockIn: Object {
    @Persisted(primaryKey: true) var id: String = UUID().uuidString
    @Persisted var userId: String = ""
    @Persisted var submittedAt: Date = Date()
    @Persisted var latitude: Double = 0
    @Persisted var longitude: Double = 0
    @Persisted var deviceFingerprint: String = ""
    @Persisted var deviceIP: String = ""
    @Persisted var geofenceResult: Bool = false    // true = within geofence
    @Persisted var ipAllowlistResult: Bool = false // true = IP allowed
    @Persisted var fingerprintMatch: Bool = false  // true = fingerprint matches
    @Persisted var timeDriftSeconds: Double = 0
    @Persisted var timeDriftFlagged: Bool = false  // true = >2 min drift
    @Persisted var violationCount: Int = 0
    @Persisted var riskLevel: RiskLevel = .low
    @Persisted var status: ClockInStatus = .approved
    @Persisted var reviewerId: String? = nil
    @Persisted var reviewNotes: String = ""
    @Persisted var reviewedAt: Date? = nil
    @Persisted var siteId: String = ""
    // Tags
    @Persisted var tagSite: String = ""
    @Persisted var tagDepartment: String = ""
    @Persisted var tagConfidentiality: String = "Internal"
    @Persisted var tagRetentionClass: String = "Operational"
}
