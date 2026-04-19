import Foundation
import RealmSwift

class SecurityQuestion: EmbeddedObject {
    @Persisted var questionId: Int = 0
    @Persisted var questionText: String = ""
    @Persisted var answerHash: String = ""
}
