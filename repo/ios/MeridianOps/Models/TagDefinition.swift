import Foundation
import RealmSwift

enum TagCategory: String, PersistableEnum {
    case site = "site"
    case department = "department"
    case confidentiality = "confidentiality"
    case retentionClass = "retentionClass"
}

class TagDefinition: Object {
    @Persisted(primaryKey: true) var id: String = UUID().uuidString
    @Persisted var category: TagCategory = .site
    @Persisted var value: String = ""
    @Persisted var displayName: String = ""
    @Persisted var isActive: Bool = true
    @Persisted var createdAt: Date = Date()
}
