import Foundation

// MARK: - SecurityQuestionAnswer

struct SecurityQuestionAnswer {
    var questionId: String
    var questionText: String
    var answer: String
}

// MARK: - RegisterRequest

struct RegisterRequest {
    let username: String
    let password: String
    let role: UserRole
    let securityQuestions: [SecurityQuestionAnswer]
    let organizationalUnit: String
}

// MARK: - PasswordRule

struct PasswordRule {
    let description: String
    let isSatisfied: (String) -> Bool

    static let allRules: [PasswordRule] = [
        PasswordRule(description: "At least 10 characters") { $0.count >= 10 },
        PasswordRule(description: "Contains uppercase letter") { $0.contains(where: \.isUppercase) },
        PasswordRule(description: "Contains lowercase letter") { $0.contains(where: \.isLowercase) },
        PasswordRule(description: "Contains a digit") { $0.contains(where: \.isNumber) },
        PasswordRule(description: "Contains special character") {
            $0.contains(where: { "!@#$%^&*()_+-=[]{}|;':\",./<>?".contains($0) })
        }
    ]
}
