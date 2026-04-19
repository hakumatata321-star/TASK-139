import Foundation
import RealmSwift

class Session: Object {
    @Persisted(primaryKey: true) var id: String = UUID().uuidString
    @Persisted var userId: String = ""
    @Persisted var token: String = ""
    @Persisted var deviceFingerprint: String = ""
    @Persisted var expiresAt: Date = Date()
    @Persisted var createdAt: Date = Date()
    @Persisted var isRevoked: Bool = false
}
