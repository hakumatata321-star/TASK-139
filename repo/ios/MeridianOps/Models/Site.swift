import Foundation
import RealmSwift

class Site: Object {
    @Persisted(primaryKey: true) var id: String = UUID().uuidString
    @Persisted var name: String = ""
    @Persisted var latitude: Double = 0
    @Persisted var longitude: Double = 0
    @Persisted var radiusFeet: Double = 500  // 500-1000 ft
    @Persisted var isActive: Bool = true
    @Persisted var organizationalUnit: String = ""
    @Persisted var createdAt: Date = Date()
    @Persisted var updatedAt: Date = Date()
}
