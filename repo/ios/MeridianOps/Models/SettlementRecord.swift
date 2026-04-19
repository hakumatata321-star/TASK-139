import Foundation
import RealmSwift

class SettlementRecord: Object {
    @Persisted(primaryKey: true) var id: String = UUID().uuidString
    @Persisted var supplierId: String = ""
    @Persisted var purchaseOrderId: String = ""
    @Persisted var receiptDate: Date = Date()
    @Persisted var paymentTerms: PaymentTerms = .net30
    @Persisted var dueDate: Date = Date()
    @Persisted var amount: Double = 0
    @Persisted var isPaid: Bool = false
    @Persisted var paidAt: Date? = nil
    @Persisted var paidAmount: Double = 0
    @Persisted var isOverdue: Bool = false
    @Persisted var notes: String = ""
    @Persisted var createdAt: Date = Date()
    // Tags
    @Persisted var tagSite: String = ""
    @Persisted var tagDepartment: String = ""
    @Persisted var tagConfidentiality: String = "Confidential"
    @Persisted var tagRetentionClass: String = "Regulated"
}
