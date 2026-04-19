import Foundation
import RealmSwift

enum DiscrepancyReason: String, PersistableEnum {
    case none = "none"
    case quantity = "quantity"
    case damage = "damage"
    case wrongItem = "wrongItem"
}

class POLineItem: EmbeddedObject {
    @Persisted var id: String = UUID().uuidString
    @Persisted var productDescription: String = ""
    @Persisted var sku: String = ""
    @Persisted var quantity: Int = 0
    @Persisted var unitPrice: Double = 0
    @Persisted var lineTotal: Double = 0
    @Persisted var receivedQuantity: Int = 0
    @Persisted var discrepancyReason: DiscrepancyReason = .none
    @Persisted var discrepancyNotes: String = ""
}
