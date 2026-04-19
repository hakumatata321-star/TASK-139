import Foundation
import RealmSwift

class PurchasingPlan: Object {
    @Persisted(primaryKey: true) var id: String = UUID().uuidString
    @Persisted var title: String = ""
    @Persisted var fiscalPeriod: String = ""  // e.g. "FY2025-Q1"
    @Persisted var organizationalUnit: String = ""
    @Persisted var budgetAmount: Double = 0
    @Persisted var actualSpend: Double = 0
    @Persisted var createdById: String = ""
    @Persisted var createdAt: Date = Date()
    @Persisted var updatedAt: Date = Date()
    // Tags
    @Persisted var tagSite: String = ""
    @Persisted var tagDepartment: String = ""
    @Persisted var tagConfidentiality: String = "Internal"
    @Persisted var tagRetentionClass: String = "Regulated"
}
