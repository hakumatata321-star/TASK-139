import Foundation

// MARK: - SecurityQuestionService

final class SecurityQuestionService {

    static let shared = SecurityQuestionService()
    private init() {}

    // MARK: - Predefined Questions

    static let questions: [(id: Int, text: String)] = [
        (1,  "What is the name of your first pet?"),
        (2,  "What city were you born in?"),
        (3,  "What is your mother's maiden name?"),
        (4,  "What was the name of your elementary school?"),
        (5,  "What is the name of your childhood best friend?"),
        (6,  "What was the make of your first car?"),
        (7,  "What is your oldest sibling's middle name?"),
        (8,  "What city did you live in when you were 10 years old?"),
        (9,  "What was the name of your first employer?"),
        (10, "What is your maternal grandmother's maiden name?"),
        (11, "What was the first concert you attended?"),
        (12, "What was the name of your childhood imaginary friend?")
    ]

    // MARK: - Question Lookup

    /// Returns the question text for a given ID, or an empty string if not found.
    func questionText(for id: Int) -> String {
        return SecurityQuestionService.questions
            .first(where: { $0.id == id })?
            .text ?? ""
    }

    // MARK: - Answer Verification

    /// Verifies that at least 2 of the provided answers match their stored hashes.
    /// Comparison is case-insensitive and whitespace-trimmed.
    ///
    /// - Parameters:
    ///   - stored:   The `SecurityQuestion` objects persisted in Realm (containing hashes).
    ///   - provided: Tuples of `(questionId, plainTextAnswer)` submitted by the user.
    /// - Returns: `true` when 2 or more answers are correct.
    func verifyAnswers(stored: [SecurityQuestion],
                       provided: [(questionId: Int, answer: String)]) -> Bool {

        var correctCount = 0

        for submission in provided {
            guard let storedQ = stored.first(where: { $0.questionId == submission.questionId }) else {
                continue
            }
            if verifyAnswer(submission.answer, hash: storedQ.answerHash) {
                correctCount += 1
            }
        }

        return correctCount >= 2
    }

    // MARK: - Hashing

    /// Returns a PBKDF2-SHA256 hash of a security answer (normalised: lowercased, trimmed).
    func hashAnswer(_ answer: String) -> String {
        let normalised = answer.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return HashingService.shared.hashPassword(normalised)
    }

    /// Verifies a plain-text answer against its stored PBKDF2 hash.
    func verifyAnswer(_ answer: String, hash: String) -> Bool {
        let normalised = answer.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return HashingService.shared.verifyPassword(normalised, hash: hash)
    }
}
