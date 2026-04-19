import Foundation
import RealmSwift

enum POStatus: String, PersistableEnum {
    case draft = "draft"
    case submitted = "submitted"
    case approved = "approved"
    case received = "received"
    case closed = "closed"
    case cancelled = "cancelled"
}

class POStatusHistory: EmbeddedObject {
    @Persisted var status: POStatus = .draft
    @Persisted var changedById: String = ""
    @Persisted var changedAt: Date = Date()
    @Persisted var notes: String = ""
}

class PurchaseOrder: Object {
    @Persisted(primaryKey: true) var id: String = UUID().uuidString
    @Persisted var poNumber: String = ""  // PO-YYYY-NNNN
    @Persisted var supplierId: String = ""
    @Persisted var supplierRef: String = ""
    @Persisted var planId: String = ""
    @Persisted var status: POStatus = .draft
    @Persisted var lineItems: List<POLineItem>
    @Persisted var statusHistory: List<POStatusHistory>
    @Persisted var totalAmount: Double = 0
    @Persisted var createdById: String = ""
    @Persisted var createdAt: Date = Date()
    @Persisted var updatedAt: Date = Date()
    @Persisted var expectedDelivery: Date? = nil
    @Persisted var notes: String = ""
    // Tags
    @Persisted var tagSite: String = ""
    @Persisted var tagDepartment: String = ""
    @Persisted var tagConfidentiality: String = "Confidential"
    @Persisted var tagRetentionClass: String = "Regulated"
}
