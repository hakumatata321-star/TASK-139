import Foundation
import RealmSwift

enum UserRole: String, PersistableEnum {
    case administrator = "administrator"
    case contentEditor = "contentEditor"
    case standardUser = "standardUser"

    var isAdmin: Bool { self == .administrator }
    var canEditContent: Bool { self == .administrator || self == .contentEditor }
}

class User: Object {
    @Persisted(primaryKey: true) var id: String = UUID().uuidString
    @Persisted var username: String = ""
    @Persisted var passwordHash: String = ""
    @Persisted var role: UserRole = .standardUser
    @Persisted var isActive: Bool = true
    @Persisted var failedLoginAttempts: Int = 0
    @Persisted var lockedUntil: Date? = nil
    @Persisted var biometricEnrolled: Bool = false
    @Persisted var deviceFingerprint: String = ""
    @Persisted var lastLoginAt: Date? = nil
    @Persisted var createdAt: Date = Date()
    @Persisted var updatedAt: Date = Date()
    @Persisted var consentAcceptedAt: Date? = nil
    @Persisted var securityQuestions: List<SecurityQuestion>
    // Tags
    @Persisted var tagSite: String = ""
    @Persisted var tagDepartment: String = ""
    @Persisted var tagConfidentiality: String = "Internal"
    @Persisted var tagRetentionClass: String = "Operational"
    // OU
    @Persisted var organizationalUnit: String = ""
}
