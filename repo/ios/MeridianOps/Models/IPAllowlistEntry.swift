import Foundation
import RealmSwift

class IPAllowlistEntry: Object {
    @Persisted(primaryKey: true) var id: String = UUID().uuidString
    @Persisted var cidr: String = ""   // e.g. "192.168.1.0/24"
    @Persisted var label: String = ""
    @Persisted var siteId: String = ""
    @Persisted var isActive: Bool = true
    @Persisted var createdAt: Date = Date()
}
