import Foundation
import RealmSwift

class ResourceProgress: Object {
    @Persisted(primaryKey: true) var id: String = UUID().uuidString
    @Persisted var userId: String = ""
    @Persisted var courseId: String = ""
    @Persisted var resourceId: String = ""
    @Persisted var playbackPosition: Double = 0  // seconds for video
    @Persisted var isCompleted: Bool = false
    @Persisted var completedAt: Date? = nil
    @Persisted var updatedAt: Date = Date()
}
