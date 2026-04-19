import Foundation
import RealmSwift

class BackupManifest: Object {
    @Persisted(primaryKey: true) var id: String = UUID().uuidString
    @Persisted var createdAt: Date = Date()
    @Persisted var schemaVersion: Int = 1
    @Persisted var filePath: String = ""
    @Persisted var fileSize: Int64 = 0
    @Persisted var recordCountJSON: String = "{}"  // JSON map of model name to count
    @Persisted var isEncrypted: Bool = true
    @Persisted var createdById: String = ""
    @Persisted var restoredAt: Date? = nil
}
