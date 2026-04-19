import Foundation
import RealmSwift

class SystemConfig: Object {
    @Persisted(primaryKey: true) var key: String = ""
    @Persisted var value: String = ""
    @Persisted var updatedAt: Date = Date()
    @Persisted var updatedById: String = ""
}
