import Foundation
import RealmSwift

enum CourseStatus: String, PersistableEnum {
    case draft = "draft"
    case published = "published"
    case archived = "archived"
}

class Course: Object {
    @Persisted(primaryKey: true) var id: String = UUID().uuidString
    @Persisted var title: String = ""
    @Persisted var courseDescription: String = ""
    @Persisted var authorId: String = ""
    @Persisted var status: CourseStatus = .draft
    @Persisted var coverImagePath: String = ""
    @Persisted var currentVersion: Int = 1
    @Persisted var releaseRoles: List<String>  // roles allowed to see
    @Persisted var releaseOUs: List<String>    // OUs allowed to see
    @Persisted var chapters: List<Chapter>
    @Persisted var createdAt: Date = Date()
    @Persisted var updatedAt: Date = Date()
    @Persisted var publishedAt: Date? = nil
    @Persisted var archivedAt: Date? = nil
    // Tags
    @Persisted var tagSite: String = ""
    @Persisted var tagDepartment: String = ""
    @Persisted var tagConfidentiality: String = "Internal"
    @Persisted var tagRetentionClass: String = "Operational"
}
