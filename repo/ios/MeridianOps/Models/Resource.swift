import Foundation
import RealmSwift

enum ResourceType: String, PersistableEnum {
    case pdf = "pdf"
    case docx = "docx"
    case mp4 = "mp4"
    case url = "url"
}

class Resource: EmbeddedObject {
    @Persisted var id: String = UUID().uuidString
    @Persisted var title: String = ""
    @Persisted var type: ResourceType = .url
    @Persisted var filePath: String = ""   // local file path for PDF/DOCX/MP4
    @Persisted var urlReference: String = "" // URL as plain text for type=url
    @Persisted var fileSize: Int64 = 0
    @Persisted var position: Int = 0
    @Persisted var createdAt: Date = Date()
}
