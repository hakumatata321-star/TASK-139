import Foundation
import RealmSwift

class ReceivingLineResult: EmbeddedObject {
    @Persisted var lineItemId: String = ""
    @Persisted var orderedQuantity: Int = 0
    @Persisted var receivedQuantity: Int = 0
    @Persisted var discrepancyReason: DiscrepancyReason = .none
    @Persisted var notes: String = ""
}

class ReceivingRecord: Object {
    @Persisted(primaryKey: true) var id: String = UUID().uuidString
    @Persisted var purchaseOrderId: String = ""
    @Persisted var inspectorId: String = ""
    @Persisted var receivedDate: Date = Date()
    @Persisted var lineResults: List<ReceivingLineResult>
    @Persisted var overallNotes: String = ""
    @Persisted var hasDiscrepancies: Bool = false
    @Persisted var createdAt: Date = Date()
    // Tags
    @Persisted var tagSite: String = ""
    @Persisted var tagDepartment: String = ""
    @Persisted var tagConfidentiality: String = "Internal"
    @Persisted var tagRetentionClass: String = "Regulated"
}
