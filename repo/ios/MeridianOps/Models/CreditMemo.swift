import Foundation
import RealmSwift

class CreditMemo: Object {
    @Persisted(primaryKey: true) var id: String = UUID().uuidString
    @Persisted var memoNumber: String = ""  // CM-YYYY-NNNN
    @Persisted var supplierId: String = ""
    @Persisted var purchaseReturnId: String = ""
    @Persisted var amount: Double = 0
    @Persisted var isApplied: Bool = false
    @Persisted var appliedAt: Date? = nil
    @Persisted var appliedToPOId: String = ""
    @Persisted var notes: String = ""
    @Persisted var createdAt: Date = Date()
    // Tags
    @Persisted var tagSite: String = ""
    @Persisted var tagDepartment: String = ""
    @Persisted var tagConfidentiality: String = "Confidential"
    @Persisted var tagRetentionClass: String = "Regulated"
}
