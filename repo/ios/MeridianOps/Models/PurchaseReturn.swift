import Foundation
import RealmSwift

enum ReturnStatus: String, PersistableEnum {
    case pending = "pending"
    case approved = "approved"
    case rejected = "rejected"
    case processed = "processed"
}

class ReturnLineItem: EmbeddedObject {
    @Persisted var poLineItemId: String = ""
    @Persisted var returnQuantity: Int = 0
    @Persisted var returnAmount: Double = 0
    @Persisted var reason: DiscrepancyReason = .none
    @Persisted var notes: String = ""
}

class PurchaseReturn: Object {
    @Persisted(primaryKey: true) var id: String = UUID().uuidString
    @Persisted var returnNumber: String = ""  // RET-YYYY-NNNN
    @Persisted var receivingRecordId: String = ""
    @Persisted var purchaseOrderId: String = ""
    @Persisted var supplierId: String = ""
    @Persisted var status: ReturnStatus = .pending
    @Persisted var lineItems: List<ReturnLineItem>
    @Persisted var totalReturnAmount: Double = 0
    @Persisted var requestedById: String = ""
    @Persisted var approvedById: String? = nil
    @Persisted var approvedAt: Date? = nil
    @Persisted var approvalNotes: String = ""
    @Persisted var createdAt: Date = Date()
    @Persisted var updatedAt: Date = Date()
    // Tags
    @Persisted var tagSite: String = ""
    @Persisted var tagDepartment: String = ""
    @Persisted var tagConfidentiality: String = "Confidential"
    @Persisted var tagRetentionClass: String = "Regulated"
}
