import Foundation
import RealmSwift

enum PaymentTerms: String, PersistableEnum {
    case net15 = "net15"
    case net30 = "net30"
    case net45 = "net45"
}

enum SupplierStatus: String, PersistableEnum {
    case active = "active"
    case inactive = "inactive"
    case suspended = "suspended"
}

class Supplier: Object {
    @Persisted(primaryKey: true) var id: String = UUID().uuidString
    @Persisted var name: String = ""
    @Persisted var contactName: String = ""
    // Encrypted PII - stored as AES-256-GCM ciphertext base64
    @Persisted var encryptedEmail: String = ""
    @Persisted var encryptedPhone: String = ""
    @Persisted var encryptedBankInfo: String = ""
    @Persisted var address: String = ""
    @Persisted var paymentTerms: PaymentTerms = .net30
    @Persisted var creditLimit: Double = 25000.0
    @Persisted var outstandingBalance: Double = 0.0
    @Persisted var status: SupplierStatus = .active
    @Persisted var createdAt: Date = Date()
    @Persisted var updatedAt: Date = Date()
    // Tags
    @Persisted var tagSite: String = ""
    @Persisted var tagDepartment: String = ""
    @Persisted var tagConfidentiality: String = "Confidential"
    @Persisted var tagRetentionClass: String = "Regulated"
}
