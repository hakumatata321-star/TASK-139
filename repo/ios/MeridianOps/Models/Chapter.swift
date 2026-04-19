import Foundation
import RealmSwift

class Chapter: EmbeddedObject {
    @Persisted var id: String = UUID().uuidString
    @Persisted var title: String = ""
    @Persisted var position: Int = 0
    @Persisted var resources: List<Resource>
    @Persisted var createdAt: Date = Date()
}
