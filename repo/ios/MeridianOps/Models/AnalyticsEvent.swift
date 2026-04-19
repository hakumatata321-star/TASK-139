import Foundation
import RealmSwift

class AnalyticsEvent: Object {
    @Persisted(primaryKey: true) var id: String = UUID().uuidString
    @Persisted var eventType: String = ""  // course_view, course_complete, course_share, user_login, clockin_submit
    @Persisted var userId: String = ""
    @Persisted var courseId: String = ""
    @Persisted var metadataJSON: String = "{}"
    @Persisted var recordedAt: Date = Date()
    // Tags
    @Persisted var tagSite: String = ""
    @Persisted var tagDepartment: String = ""
    @Persisted var tagConfidentiality: String = "Internal"
    @Persisted var tagRetentionClass: String = "Operational"
}
