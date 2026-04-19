import Foundation
import RealmSwift
import RxSwift
import RxCocoa

// MARK: - Auth Errors

enum AuthError: Error, LocalizedError {
    case usernameAlreadyTaken
    case invalidUsername
    case invalidCredentials
    case accountLocked(remainingSeconds: TimeInterval)
    case passwordTooWeak(String)
    case userNotFound
    case securityQuestionsNotSet
    case invalidSecurityAnswers
    case sessionExpired
    case newDeviceDetected
    case biometricNotSupported
    case consentAlreadyRecorded
    case passwordMismatch
    case weakPassword
    case missingRole
    case unknown(String)

    var errorDescription: String? {
        switch self {
        case .usernameAlreadyTaken:
            return "Username is already in use."
        case .invalidUsername:
            return "Username must be 3-64 characters."
        case .invalidCredentials:
            return "Invalid username or password."
        case .accountLocked(let secs):
            let mins = Int(ceil(secs / 60))
            return "Account is locked. Try again in \(mins) minute(s)."
        case .passwordTooWeak(let reason):
            return "Password does not meet requirements: \(reason)"
        case .userNotFound:
            return "No account found for that username."
        case .securityQuestionsNotSet:
            return "Security questions have not been configured for this account."
        case .invalidSecurityAnswers:
            return "One or more security answers are incorrect."
        case .sessionExpired:
            return "Your session has expired. Please log in again."
        case .newDeviceDetected:
            return "Sign-in from a new device requires additional verification."
        case .biometricNotSupported:
            return "Biometric authentication is not available on this device."
        case .consentAlreadyRecorded:
            return "Consent has already been recorded for this user."
        case .passwordMismatch:
            return "Passwords do not match."
        case .weakPassword:
            return "Password does not meet complexity requirements."
        case .missingRole:
            return "Please select a role."
        case .unknown(let msg):
            return msg
        }
    }

    var userFacingMessage: String { errorDescription ?? "An unknown error occurred." }
}

// MARK: - AuthService

final class AuthService {

    static let shared = AuthService()

    private let hashingService    = HashingService.shared
    private let keychainService   = KeychainService.shared
    private let auditLog          = AuditLogService.shared
    private let maxLoginAttempts  = 10
    private let lockoutDuration: TimeInterval = 15 * 60   // 15 minutes
    private let sessionDuration: TimeInterval = 8 * 60 * 60  // 8 hours

    var currentUser: User?
    var currentUserId: String { currentUser?.id ?? "" }
    var isLoggedIn: Bool { currentUser != nil }

    let sessionExpired = PublishSubject<Void>()

    private init() {}

    // MARK: - Registration

    func register(username: String,
                  password: String,
                  role: UserRole,
                  securityQuestions: [(questionId: Int, questionText: String, answer: String)],
                  organizationalUnit: String) throws -> User {

        guard username.count >= 3 && username.count <= 64 else {
            throw AuthError.invalidUsername
        }

        let realm = RealmManager.shared.realm
        let existing = realm.objects(User.self).filter("username == %@", username).first
        guard existing == nil else {
            throw AuthError.usernameAlreadyTaken
        }

        try validatePasswordComplexity(password)

        let user = User()
        user.username             = username
        user.passwordHash         = hashingService.hashPassword(password)
        user.role                 = role
        user.organizationalUnit   = organizationalUnit
        user.isActive             = true
        user.createdAt            = Date()
        user.updatedAt            = Date()

        let sqService = SecurityQuestionService.shared
        for sq in securityQuestions {
            let sqObj              = SecurityQuestion()
            sqObj.questionId       = sq.questionId
            sqObj.questionText     = sq.questionText
            sqObj.answerHash       = sqService.hashAnswer(sq.answer)
            user.securityQuestions.append(sqObj)
        }

        try RealmManager.shared.write { realm in
            realm.add(user)
        }

        try auditLog.log(
            eventType: "user_registered",
            actorId: user.id,
            targetId: user.id,
            targetType: "User",
            metadata: ["role": role.rawValue, "ou": organizationalUnit]
        )

        return user
    }

    func register(request: RegisterRequest) -> Observable<User> {
        return Observable.create { [weak self] observer in
            guard let self = self else { return Disposables.create() }
            do {
                let sqs = request.securityQuestions.map {
                    (questionId: Int($0.questionId) ?? 0, questionText: $0.questionText, answer: $0.answer)
                }
                let user = try self.register(
                    username: request.username,
                    password: request.password,
                    role: request.role,
                    securityQuestions: sqs,
                    organizationalUnit: request.organizationalUnit
                )
                observer.onNext(user)
                observer.onCompleted()
            } catch {
                observer.onError(error)
            }
            return Disposables.create()
        }
    }

    // MARK: - Login

    func login(username: String,
               password: String,
               deviceFingerprint: String) throws -> Session {

        let realm = RealmManager.shared.realm
        guard let user = realm.objects(User.self).filter("username == %@", username).first else {
            throw AuthError.invalidCredentials
        }

        if isAccountLocked(user) {
            let remaining = remainingLockoutSeconds(user)
            throw AuthError.accountLocked(remainingSeconds: remaining)
        }

        guard hashingService.verifyPassword(password, hash: user.passwordHash) else {
            try RealmManager.shared.write { _ in
                user.failedLoginAttempts += 1
                if user.failedLoginAttempts >= maxLoginAttempts {
                    user.lockedUntil = Date().addingTimeInterval(lockoutDuration)
                }
                user.updatedAt = Date()
            }
            try? auditLog.log(
                eventType: "login_failed",
                actorId: user.id,
                targetId: user.id,
                targetType: "User",
                metadata: ["attempts": String(user.failedLoginAttempts)]
            )
            throw AuthError.invalidCredentials
        }

        // New-device step-up: if the user has prior sessions and this fingerprint is new, reject.
        let priorSessions = realm.objects(Session.self).filter("userId == %@ AND isRevoked == false", user.id)
        if !priorSessions.isEmpty && !priorSessions.contains(where: { $0.deviceFingerprint == deviceFingerprint }) {
            throw AuthError.newDeviceDetected
        }

        // Successful — reset failure counter
        let token = generateToken()
        let expiresAt = Date().addingTimeInterval(sessionDuration)

        let session = Session()
        session.userId            = user.id
        session.token             = token
        session.deviceFingerprint = deviceFingerprint
        session.expiresAt         = expiresAt
        session.createdAt         = Date()
        session.isRevoked         = false

        try RealmManager.shared.write { realm in
            user.failedLoginAttempts = 0
            user.lockedUntil         = nil
            user.lastLoginAt         = Date()
            user.deviceFingerprint   = deviceFingerprint
            user.updatedAt           = Date()
            realm.add(session)
        }

        currentUser = user

        TimeDriftService.shared.recordTrustedSync(date: Date())

        try auditLog.log(
            eventType: "user_login",
            actorId: user.id,
            targetId: user.id,
            targetType: "User",
            metadata: ["deviceFingerprint": deviceFingerprint]
        )

        return session
    }

    // MARK: - Lockout

    func isAccountLocked(_ user: User) -> Bool {
        guard let lockedUntil = user.lockedUntil else { return false }
        return lockedUntil > Date()
    }

    func remainingLockoutSeconds(_ user: User) -> TimeInterval {
        guard let lockedUntil = user.lockedUntil else { return 0 }
        let remaining = lockedUntil.timeIntervalSince(Date())
        return max(0, remaining)
    }

    // MARK: - Password Validation

    func validatePasswordComplexity(_ password: String) throws {
        if password.count < 10 {
            throw AuthError.passwordTooWeak("Must be at least 10 characters.")
        }
        let hasDigit = password.contains(where: { $0.isNumber })
        if !hasDigit {
            throw AuthError.passwordTooWeak("Must contain at least one digit.")
        }
        let symbolSet = CharacterSet(charactersIn: "!@#$%^&*()_+-=[]{}|;':\",./<>?")
        let hasSymbol = password.unicodeScalars.contains(where: { symbolSet.contains($0) })
        if !hasSymbol {
            throw AuthError.passwordTooWeak("Must contain at least one symbol (!@#$%^&*()_+-=[]{}|;':\",./<>?).")
        }
    }

    // MARK: - Password Recovery

    func getSecurityQuestions(for username: String) throws -> [SecurityQuestion] {
        let realm = RealmManager.shared.realm
        guard let user = realm.objects(User.self).filter("username == %@", username).first else {
            throw AuthError.userNotFound
        }
        guard !user.securityQuestions.isEmpty else {
            throw AuthError.securityQuestionsNotSet
        }
        return Array(user.securityQuestions)
    }

    func validateSecurityAnswers(username: String,
                                 answers: [(questionId: Int, answer: String)]) throws -> Bool {
        let realm = RealmManager.shared.realm
        guard let user = realm.objects(User.self).filter("username == %@", username).first else {
            throw AuthError.userNotFound
        }
        let storedQuestions = Array(user.securityQuestions)
        let valid = SecurityQuestionService.shared.verifyAnswers(
            stored: storedQuestions,
            provided: answers
        )
        if !valid {
            throw AuthError.invalidSecurityAnswers
        }
        return true
    }

    func resetPassword(username: String, newPassword: String) throws {
        try validatePasswordComplexity(newPassword)
        let realm = RealmManager.shared.realm
        guard let user = realm.objects(User.self).filter("username == %@", username).first else {
            throw AuthError.userNotFound
        }
        let newHash = hashingService.hashPassword(newPassword)
        try RealmManager.shared.write { _ in
            user.passwordHash         = newHash
            user.failedLoginAttempts  = 0
            user.lockedUntil          = nil
            user.updatedAt            = Date()
        }
        try auditLog.log(
            eventType: "password_reset",
            actorId: user.id,
            targetId: user.id,
            targetType: "User",
            metadata: [:]
        )
    }

    // MARK: - Session Management

    func logout() {
        guard let user = currentUser else { return }
        let realm = RealmManager.shared.realm
        // Revoke all active sessions for the current user
        let sessions = realm.objects(Session.self)
            .filter("userId == %@ AND isRevoked == false", user.id)
        try? RealmManager.shared.write { _ in
            for session in sessions {
                session.isRevoked = true
            }
        }
        try? auditLog.log(
            eventType: "user_logout",
            actorId: user.id,
            targetId: user.id,
            targetType: "User",
            metadata: [:]
        )
        currentUser = nil
    }

    func invalidateExpiredSessions() throws {
        let realm = RealmManager.shared.realm
        let now = Date()
        let expired = realm.objects(Session.self)
            .filter("expiresAt <= %@ AND isRevoked == false", now)
        let affectedUserIds = Set(expired.map { $0.userId })
        try RealmManager.shared.write { _ in
            for session in expired {
                session.isRevoked = true
            }
        }
        if let uid = currentUser?.id, affectedUserIds.contains(uid) {
            currentUser = nil
            sessionExpired.onNext(())
        }
    }

    // MARK: - Biometric Session Restore

    /// Restores an existing valid session using biometric authentication.
    /// Reads the enrolled user id from Keychain, then finds a non-expired, non-revoked
    /// session for that user in Realm. Returns the session without calling login() with
    /// an empty password. Throws AuthError.sessionExpired if no valid session is found.
    func restoreSessionWithBiometric(deviceFingerprint: String) throws -> Session {
        // Read the biometric enrollment entry: "enrolled:<userId>"
        guard let enrolled = try? keychainService.getString(.biometricEnrollment),
              enrolled.hasPrefix("enrolled:") else {
            throw AuthError.sessionExpired
        }
        let userId = String(enrolled.dropFirst("enrolled:".count))

        let realm = RealmManager.shared.realm

        guard let user = realm.objects(User.self).filter("id == %@", userId).first else {
            throw AuthError.userNotFound
        }

        let now = Date()
        guard let session = realm.objects(Session.self)
            .filter("userId == %@ AND isRevoked == false AND expiresAt > %@", userId, now)
            .sorted(byKeyPath: "expiresAt", ascending: false)
            .first else {
            throw AuthError.sessionExpired
        }

        currentUser = user

        try? auditLog.log(
            eventType: "biometric_login",
            actorId: userId,
            targetId: userId,
            targetType: "User",
            metadata: ["deviceFingerprint": deviceFingerprint]
        )

        return session
    }

    // MARK: - Biometric Enrollment

    func enrollBiometric(for userId: String) throws {
        guard BiometricService.shared.isBiometricAvailable() else {
            throw AuthError.biometricNotSupported
        }
        let realm = RealmManager.shared.realm
        guard let user = realm.objects(User.self).filter("id == %@", userId).first else {
            throw AuthError.userNotFound
        }
        try keychainService.setString("enrolled:\(userId)", for: .biometricEnrollment)
        try RealmManager.shared.write { _ in
            user.biometricEnrolled = true
            user.updatedAt = Date()
        }
        try auditLog.log(
            eventType: "biometric_enrolled",
            actorId: userId,
            targetId: userId,
            targetType: "User",
            metadata: [:]
        )
    }

    func disableBiometric(for userId: String) throws {
        let realm = RealmManager.shared.realm
        guard let user = realm.objects(User.self).filter("id == %@", userId).first else {
            throw AuthError.userNotFound
        }
        try? keychainService.delete(.biometricEnrollment)
        try RealmManager.shared.write { _ in
            user.biometricEnrolled = false
            user.updatedAt = Date()
        }
        try auditLog.log(
            eventType: "biometric_disabled",
            actorId: userId,
            targetId: userId,
            targetType: "User",
            metadata: [:]
        )
    }

    // MARK: - GDPR Consent

    func recordConsent(for userId: String) throws {
        let realm = RealmManager.shared.realm
        guard let user = realm.objects(User.self).filter("id == %@", userId).first else {
            throw AuthError.userNotFound
        }
        if user.consentAcceptedAt != nil {
            throw AuthError.consentAlreadyRecorded
        }
        let now = Date()
        try RealmManager.shared.write { _ in
            user.consentAcceptedAt = now
            user.updatedAt = now
        }
        try auditLog.log(
            eventType: "gdpr_consent_recorded",
            actorId: userId,
            targetId: userId,
            targetType: "User",
            metadata: ["consentAt": ISO8601DateFormatter().string(from: now)]
        )
    }

    // MARK: - Private Helpers

    private func generateToken() -> String {
        var bytes = [UInt8](repeating: 0, count: 32)
        _ = SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes)
        return Data(bytes).base64EncodedString()
    }
}
