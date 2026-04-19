import Foundation
import RealmSwift

class CourseVersion: Object {
    @Persisted(primaryKey: true) var id: String = UUID().uuidString
    @Persisted var courseId: String = ""
    @Persisted var version: Int = 1
    @Persisted var authorId: String = ""
    @Persisted var changeNote: String = ""
    @Persisted var snapshotJSON: String = ""  // full JSON snapshot of course at this version
    @Persisted var createdAt: Date = Date()
}
