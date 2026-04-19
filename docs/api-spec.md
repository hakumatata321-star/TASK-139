# MeridianOps — Local Service API Specification

## Note on "API" in a Local-Only App

MeridianOps has no network API. This document specifies the **internal Swift service interfaces** — the contracts between the ViewModel/UseCase layer and the Service/Repository layer. These serve as the authoritative interface specification analogous to a REST API spec in a networked application.

All interfaces are Swift protocols. Concrete implementations are injected via Coordinator-level dependency injection.

---

## 1. Auth Service Protocol

### `AuthServiceProtocol`

```swift
protocol AuthServiceProtocol {
    /// Register a new user. Throws if username taken or password invalid.
    func register(username: String, password: String, organizationalUnit: String) throws -> User

    /// Authenticate with credentials. Throws on failure (see error types below).
    func login(username: String, password: String) throws -> Session

    /// Terminate the current session.
    func logout()

    /// Current active session, or nil if logged out.
    var currentSession: Session? { get }

    /// Current authenticated user, or nil.
    var currentUser: User? { get }

    /// Enable biometric unlock for the given user ID.
    func enableBiometric(for userId: String) throws

    /// Disable biometric unlock.
    func disableBiometric(for userId: String) throws

    /// Check if biometric is enrolled for this user.
    func isBiometricEnabled(for userId: String) -> Bool

    /// Lockout state for given username.
    func lockoutState(for username: String) -> LockoutState

    /// Increment failed login attempts; lock if threshold reached.
    func recordLoginFailure(for username: String) throws

    /// Reset failed login attempts on successful login.
    func resetLoginFailures(for username: String) throws
}
```

**Error Types:**
```swift
enum AuthError: Error {
    case usernameAlreadyExists
    case passwordTooShort              // < 10 characters
    case passwordMissingNumber
    case passwordMissingSymbol
    case invalidCredentials
    case accountLocked(remainingSeconds: TimeInterval)
    case userNotFound
    case sessionExpired
}
```

**Lockout State:**
```swift
enum LockoutState {
    case unlocked
    case locked(remainingSeconds: TimeInterval)
}
```

---

## 2. Security Question Service Protocol

### `SecurityQuestionServiceProtocol`

```swift
protocol SecurityQuestionServiceProtocol {
    /// All predefined questions available for selection.
    func predefinedQuestions() -> [SecurityQuestion]

    /// Save the user's selected questions and (hashed) answers.
    func saveAnswers(_ answers: [QuestionAnswer], for userId: String) throws

    /// Verify submitted answers against stored hashes.
    /// Returns how many were correct and how many are needed.
    func verifyAnswers(_ attempts: [QuestionAnswer], for userId: String) -> QuestionVerificationResult

    /// Lock recovery flow after repeated failures.
    func lockRecovery(for userId: String) throws

    /// Check current recovery lockout state.
    func recoveryLockoutState(for userId: String) -> LockoutState

    /// Increment recovery failure counter; auto-lock at threshold (5).
    func recordRecoveryFailure(for userId: String) throws

    /// Reset after successful recovery.
    func resetRecoveryState(for userId: String) throws
}
```

**Supporting Types:**
```swift
struct SecurityQuestion {
    let id: String
    let questionText: String
}

struct QuestionAnswer {
    let questionId: String
    let answerText: String   // plaintext; hashed internally
}

struct QuestionVerificationResult {
    let correctCount: Int
    let requiredCount: Int   // always 2
    var isPassing: Bool { correctCount >= requiredCount }
}
```

---

## 3. Step-Up Validator Protocol

### `StepUpValidatorProtocol`

```swift
protocol StepUpValidatorProtocol {
    /// Perform step-up validation for a critical action.
    /// Presents biometric or password UI as needed.
    /// Returns Observable that emits .success or .failure.
    func validate(
        reason: StepUpReason,
        presentingViewController: UIViewController
    ) -> Observable<StepUpResult>

    /// Check if a valid cached token exists (< 2 min old).
    func isCachedTokenValid() -> Bool

    /// Manually invalidate cached step-up token.
    func invalidateCachedToken()
}
```

**Supporting Types:**
```swift
enum StepUpReason {
    case supplierCreditLimitChange
    case returnApproval
    case courseUnpublish
    case newDeviceAccess
    case sensitiveDataView
}

enum StepUpResult {
    case success
    case failure
    case timeout
}
```

---

## 4. Biometric Service Protocol

### `BiometricServiceProtocol`

```swift
protocol BiometricServiceProtocol {
    /// Whether biometric hardware is available and enrolled.
    var isAvailable: Bool { get }

    /// Type of available biometric.
    var biometricType: LABiometryType { get }

    /// Authenticate the user. Returns Observable emitting result.
    func authenticate(reason: String) -> Observable<BiometricResult>

    /// Consecutive failure count (reset on success).
    var consecutiveFailures: Int { get }
}

enum BiometricResult {
    case success
    case failure(error: Error)
    case maxFailuresReached   // after 3 consecutive failures
    case userCancel
    case biometricNotAvailable
}
```

---

## 5. Crypto Service Protocol

### `CryptoServiceProtocol`

```swift
protocol CryptoServiceProtocol {
    /// Encrypt Data using AES-256-GCM. Key stored in Keychain by identifier.
    func encrypt(_ plaintext: Data, keyIdentifier: String) throws -> Data

    /// Decrypt Data.
    func decrypt(_ ciphertext: Data, keyIdentifier: String) throws -> Data

    /// Encrypt a String, returning Base64-encoded ciphertext.
    func encryptString(_ plaintext: String, keyIdentifier: String) throws -> String

    /// Decrypt a Base64-encoded ciphertext String.
    func decryptString(_ ciphertext: String, keyIdentifier: String) throws -> String
}
```

**Key Identifiers (Constants):**
```swift
enum CryptoKeyIdentifier {
    static let supplierEmail    = "field.supplier.email"
    static let supplierPhone    = "field.supplier.phone"
    static let supplierBankInfo = "field.supplier.bankInfo"
    static let userPII          = "field.user.pii"
    static let realm            = "database.realm.encryption"
}
```

**Error Types:**
```swift
enum CryptoError: Error {
    case encryptionFailed
    case decryptionFailed        // authentication tag mismatch
    case keyNotFound(identifier: String)
    case keychainError(OSStatus)
}
```

---

## 6. Keychain Service Protocol

### `KeychainServiceProtocol`

```swift
protocol KeychainServiceProtocol {
    func save(data: Data, for key: String, accessibility: CFString) throws
    func load(for key: String) throws -> Data
    func delete(for key: String) throws
    func exists(key: String) -> Bool

    // Convenience typed methods
    func saveString(_ string: String, for key: String) throws
    func loadString(for key: String) throws -> String
    func saveInt(_ value: Int, for key: String) throws
    func loadInt(for key: String) throws -> Int
}
```

**Keychain Keys (Constants):**
```swift
enum KeychainKey {
    static let realmEncryptionKey   = "meridianops.realm.key"
    static let deviceFingerprint    = "meridianops.device.fingerprint"
    static let stepUpToken          = "meridianops.stepup.token"
    static let stepUpTokenExpiry    = "meridianops.stepup.expiry"
    static let lastTrustedSync      = "meridianops.time.lastTrustedSync"
    static let biometricEnrollment  = "meridianops.biometric.enrolled"
    static let tlsCertificate       = "meridianops.tls.certificate"
    // Field encryption keys use CryptoKeyIdentifier values as keys
}
```

---

## 7. Course Repository Protocol

### `CourseRepositoryProtocol`

```swift
protocol CourseRepositoryProtocol {
    /// Fetch courses filtered by scope (role/OU) and status.
    func courses(scope: ReleaseScope?, status: CourseStatus?) -> Observable<[Course]>

    /// Fetch a single course by ID.
    func course(byId id: String) -> Course?

    /// Save a course (create or update). Requires changeNote for published courses.
    func save(course: Course, changeNote: String?) throws

    /// Transition course status.
    func updateStatus(courseId: String, to status: CourseStatus, changeNote: String) throws

    /// Version history for a course.
    func versionHistory(courseId: String) -> Observable<[CourseVersion]>

    /// Delete a course and all associated chapters/resources/files.
    func delete(courseId: String) throws
}
```

**Supporting Types:**
```swift
struct ReleaseScope {
    let roles: [UserRole]
    let organizationalUnits: [String]
    static let all = ReleaseScope(roles: UserRole.allCases, organizationalUnits: ["all"])
}

enum CourseStatus: String {
    case draft
    case published
    case archived
}

enum UserRole: String, CaseIterable {
    case admin
    case editor
    case standardUser
}
```

---

## 8. Clock-In Repository Protocol

### `ClockInRepositoryProtocol`

```swift
protocol ClockInRepositoryProtocol {
    /// Save a new clock-in record atomically.
    func save(clockIn: ClockIn) throws

    /// Fetch clock-ins for a user (nil = all users for Admin).
    func clockIns(userId: String?, status: ClockInStatus?) -> Observable<[ClockIn]>

    /// High-risk pending review queue (Admin only).
    func pendingReviewQueue() -> Observable<[ClockIn]>

    /// Record a review decision on a clock-in.
    func recordReview(
        clockInId: String,
        decision: ReviewDecision,
        reviewNote: String,
        reviewerId: String
    ) throws
}
```

**Supporting Types:**
```swift
enum ClockInStatus: String {
    case approved
    case pendingReview
    case rejected
}

enum RiskFlag: String {
    case low
    case medium
    case high
}

enum ReviewDecision: String {
    case approved
    case rejected
}
```

---

## 9. Supplier Repository Protocol

### `SupplierRepositoryProtocol`

```swift
protocol SupplierRepositoryProtocol {
    func suppliers(status: SupplierStatus?) -> Observable<[Supplier]>
    func supplier(byId id: String) -> Supplier?
    
    /// Save supplier. Automatically encrypts PII fields.
    func save(supplier: Supplier) throws
    
    /// Update credit limit. Requires prior step-up validation.
    func updateCreditLimit(supplierId: String, newLimit: Decimal) throws

    /// Decrypt and return supplier email (caller must have Admin role).
    func decryptedEmail(supplierId: String) throws -> String
    func decryptedPhone(supplierId: String) throws -> String
    func decryptedBankInfo(supplierId: String) throws -> String

    func delete(supplierId: String) throws
}

enum SupplierStatus: String {
    case active
    case inactive
}
```

---

## 10. Purchase Order Repository Protocol

### `PurchaseOrderRepositoryProtocol`

```swift
protocol PurchaseOrderRepositoryProtocol {
    func purchaseOrders(status: POStatus?, supplierId: String?) -> Observable<[PurchaseOrder]>
    func purchaseOrder(byId id: String) -> PurchaseOrder?
    func save(purchaseOrder: PurchaseOrder) throws

    /// Validate if PO total fits within supplier's remaining credit.
    func validateCreditLimit(purchaseOrder: PurchaseOrder) -> CreditCheckResult

    /// Transition PO status. Logs status history event.
    func transition(poId: String, to status: POStatus, actorId: String, notes: String?) throws

    /// Generate next PO number in format "PO-{YYYY}-{NNNN}".
    func generatePONumber() -> String
}

enum POStatus: String {
    case draft
    case submitted
    case approved
    case received
    case closed
}

enum CreditCheckResult {
    case withinLimit(remaining: Decimal)
    case exceeds(by: Decimal)
}
```

---

## 11. Receiving Repository Protocol

### `ReceivingRepositoryProtocol`

```swift
protocol ReceivingRepositoryProtocol {
    func save(receivingRecord: ReceivingRecord) throws
    func receivingRecord(forPOId poId: String) -> ReceivingRecord?
    func receivingRecords(supplierId: String?) -> Observable<[ReceivingRecord]>
}
```

---

## 12. Return Repository Protocol

### `ReturnRepositoryProtocol`

```swift
protocol ReturnRepositoryProtocol {
    func purchaseReturns(supplierId: String?) -> Observable<[PurchaseReturn]>
    func purchaseReturn(byId id: String) -> PurchaseReturn?
    
    /// Save return. Requires prior step-up validation at call site.
    func save(purchaseReturn: PurchaseReturn) throws
    
    /// Approve return and generate credit memo. Requires step-up at call site.
    func approve(returnId: String, approverId: String) throws -> CreditMemo

    /// Generate next return number in format "RET-{YYYY}-{NNNN}".
    func generateReturnNumber() -> String
}
```

---

## 13. Analytics Event Repository Protocol

### `AnalyticsEventRepositoryProtocol`

```swift
protocol AnalyticsEventRepositoryProtocol {
    func record(event: AnalyticsEvent) throws

    func courseMetrics(courseId: String, dateRange: DateInterval) -> CourseMetrics
    func userGrowth(dateRange: DateInterval, granularity: AnalyticsGranularity) -> [UserGrowthPoint]
    func engagementFunnel(courseId: String) -> FunnelMetrics
    func clockInVolume(dateRange: DateInterval, granularity: AnalyticsGranularity) -> [VolumePoint]
    func topCourses(by metric: CourseMetricType, limit: Int, dateRange: DateInterval) -> [CourseRanking]
}
```

**Supporting Types:**
```swift
struct CourseMetrics {
    let courseId: String
    let totalViews: Int
    let totalReads: Int      // users who completed all chapters
    let totalShares: Int
    let uniqueUsers: Int
}

struct FunnelMetrics {
    let courseId: String
    let started: Int
    let completed: Int
    var completionRate: Double { Double(completed) / Double(max(started, 1)) }
}

enum AnalyticsGranularity { case day, week, month }
enum CourseMetricType { case views, reads, completionRate }
```

---

## 14. Audit Log Service Protocol

### `AuditLogServiceProtocol`

```swift
protocol AuditLogServiceProtocol {
    /// Append a new audit entry (atomically; assigns sequence number and chain hash).
    func log(
        event: AuditEventType,
        actorId: String,
        targetId: String?,
        metadata: [String: Any]
    ) throws

    /// Observable stream of audit entries matching filter.
    func entries(filter: AuditFilter?) -> Observable<[AuditEntry]>

    /// Verify the SHA-256 chain integrity of all stored entries.
    func verifyChainIntegrity() -> ChainVerificationResult

    /// Export all audit entries to CSV file. Returns URL on completion.
    func exportToCSV(filter: AuditFilter?) -> Observable<URL>

    /// Delete entries older than retentionDays (called by BGTask).
    func pruneExpiredEntries(retentionDays: Int) throws
}
```

**Supporting Types:**
```swift
struct AuditFilter {
    var eventTypes: [AuditEventType]?
    var actorId: String?
    var dateRange: DateInterval?
    var targetId: String?
}

enum ChainVerificationResult {
    case valid
    case tampered(at: AuditEntry)
    case emptyLog
}
```

---

## 15. Geofence Service Protocol

### `GeofenceServiceProtocol`

```swift
protocol GeofenceServiceProtocol {
    /// Check if coordinate is within any configured site geofence.
    func checkGeofence(
        coordinate: CLLocationCoordinate2D,
        sites: [Site]
    ) -> GeofenceResult
}

enum GeofenceResult {
    case onSite(siteName: String)
    case offSite
    case noSitesConfigured
}
```

---

## 16. IP Validation Service Protocol

### `IPValidationServiceProtocol`

```swift
protocol IPValidationServiceProtocol {
    /// Fetch the device's current network IP address.
    func currentDeviceIP() -> String?

    /// Validate IP against CIDR allowlist.
    func validate(ip: String?, against allowlist: [IPAllowlistEntry]) -> IPValidationResult
}

enum IPValidationResult {
    case allowed
    case blocked
    case noAllowlistConfigured
}
```

---

## 17. Device Fingerprint Service Protocol

### `DeviceFingerprintServiceProtocol`

```swift
protocol DeviceFingerprintServiceProtocol {
    /// Compute current device fingerprint (SHA-256 of device identifiers).
    func currentFingerprint() -> String

    /// Fingerprint stored in Keychain from prior enrollment.
    func storedFingerprint() -> String?

    /// Save the current fingerprint to Keychain.
    func saveFingerprint() throws

    /// Compare current to stored.
    func matchResult() -> FingerprintMatchResult
}

enum FingerprintMatchResult {
    case match
    case mismatch
    case noPriorRecord
}
```

---

## 18. Time Drift Service Protocol

### `TimeDriftServiceProtocol`

```swift
protocol TimeDriftServiceProtocol {
    /// Record the current time as a trusted checkpoint in Keychain.
    func recordTrustedSync()

    /// Check if device time has drifted > 120 seconds from last trusted sync.
    func checkDrift() -> TimeDriftResult
}

enum TimeDriftResult {
    case acceptable
    case driftDetected(seconds: Double)
    case noBaselineAvailable   // no prior trusted sync; cannot flag
}
```

---

## 19. Import Service Protocol

### `ImportServiceProtocol`

```swift
protocol ImportServiceProtocol {
    /// Validate file before import (headers, types, row count).
    func validate(fileURL: URL, entityType: ImportEntityType) throws -> ValidationResult

    /// Perform import. Runs via BGProcessingTask for > 1000 rows.
    func importFile(
        fileURL: URL,
        entityType: ImportEntityType,
        progressHandler: @escaping (Float) -> Void
    ) -> Observable<ImportResult>
}
```

**Supporting Types:**
```swift
enum ImportEntityType: String {
    case suppliers
    case courses
    case users
    case clockIns
    case purchaseOrders
}

struct ValidationResult {
    let isValid: Bool
    let rowCount: Int
    let errors: [ValidationError]
}

struct ValidationError {
    let rowNumber: Int?
    let column: String?
    let description: String
}

struct ImportResult {
    let imported: Int
    let skipped: Int     // duplicates
    let failed: Int
    let errorFileURL: URL?
}
```

---

## 20. Export Service Protocol

### `ExportServiceProtocol`

```swift
protocol ExportServiceProtocol {
    /// Export records to CSV. Returns file URL on completion.
    func exportCSV(
        type: ExportType,
        filter: ExportFilter
    ) -> Observable<URL>

    /// Export records to XLSX. Returns file URL on completion.
    func exportXLSX(
        type: ExportType,
        filter: ExportFilter
    ) -> Observable<URL>
}

enum ExportType: String {
    case courses
    case purchaseOrders
    case suppliers
    case clockIns
    case auditLog
    case apReport
    case analyticsReport
}

struct ExportFilter {
    var dateRange: DateInterval?
    var supplierId: String?
    var userId: String?
    var status: String?
}
```

---

## 21. Backup Service Protocol

### `BackupServiceProtocol`

```swift
protocol BackupServiceProtocol {
    /// Create an encrypted backup bundle. Returns URL of .backup file.
    func createBackup(passphrase: String) -> Observable<URL>

    /// List all backup manifests stored locally.
    func availableBackups() -> [BackupManifest]
}
```

### `RestoreServiceProtocol`

```swift
protocol RestoreServiceProtocol {
    /// Restore from an encrypted backup bundle.
    func restore(from fileURL: URL, passphrase: String) -> Observable<RestoreResult>
}

enum RestoreResult {
    case success(recordCounts: [String: Int])
    case failure(error: RestoreError)
}

enum RestoreError: Error {
    case decryptionFailed
    case incompatibleSchemaVersion(found: Int, required: Int)
    case corruptedBundle
    case realmWriteFailed(underlying: Error)
}
```

---

## 22. Settlement Service Protocol

### `SettlementServiceProtocol`

```swift
protocol SettlementServiceProtocol {
    /// Calculate payment due date based on receipt date and terms.
    func dueDate(receivedDate: Date, terms: PaymentTerms) -> Date

    /// Fetch all overdue (unpaid, past due date) settlement records.
    func overdueSettlements() -> [SettlementRecord]

    /// Generate settlement report for given supplier and date range.
    func settlementReport(
        supplierId: String?,
        dateRange: DateInterval
    ) -> [SettlementRecord]
}

enum PaymentTerms: String {
    case net15 = "net15"
    case net30 = "net30"
    case net45 = "net45"

    var days: Int {
        switch self {
        case .net15: return 15
        case .net30: return 30
        case .net45: return 45
        }
    }
}
```

---

## 23. File Manager Service Protocol

### `FileManagerServiceProtocol`

```swift
protocol FileManagerServiceProtocol {
    var documentsDirectory: URL { get }
    var tempDirectory: URL { get }
    var attachmentsDirectory: URL { get }

    /// Save file attachment to sandbox. Returns relative path.
    func saveAttachment(data: Data, filename: String, courseId: String) throws -> String

    /// Delete attachment securely (3-pass overwrite).
    func secureDelete(at path: String) throws

    /// Delete temp files older than the given age.
    func cleanupTempFiles(olderThan age: TimeInterval) throws
}
```

---

## 24. Data Deletion Service Protocol

### `DataDeletionServiceProtocol`

```swift
protocol DataDeletionServiceProtocol {
    /// Delete all data linked to userId. Anonymizes audit log entries.
    /// Must complete within 30 seconds.
    func deleteUserData(
        userId: String,
        requestedBy requesterId: String
    ) -> Observable<DeletionResult>
}

enum DeletionResult {
    case success(durationSeconds: TimeInterval)
    case failure(error: Error)
}
```

---

## 25. Hashing Service Protocol

### `HashingServiceProtocol`

```swift
protocol HashingServiceProtocol {
    func sha256(_ data: Data) -> Data
    func sha256Hex(_ string: String) -> String

    /// Compute a deterministic fingerprint for an importable row.
    func recordFingerprint(entityType: ImportEntityType, keyFields: [String]) -> String

    /// Compute the next audit chain hash given the previous hash and entry fields.
    func auditChainHash(
        previousHash: String,
        eventType: String,
        actorId: String,
        targetId: String?,
        timestamp: Date
    ) -> String
}
```

---

## 26. Error Response Conventions

All service methods that can fail throw typed errors. No `String` error messages are thrown — all errors are Swift `enum` cases conforming to `Error`. ViewModels translate errors to user-facing `String` messages via a `LocalizedErrorMapper`.

**Standard Error Wrapper:**
```swift
enum ServiceError: Error {
    case realmWriteFailed(underlying: Error, attempt: Int)
    case permissionDenied
    case recordNotFound(id: String)
    case validationFailed(reasons: [String])
    case backgroundTaskExpired
    case keychainUnavailable
}
```

**LocalizedErrorMapper (ViewModel-layer):**
```swift
struct LocalizedErrorMapper {
    static func message(for error: Error) -> String {
        switch error {
        case AuthError.invalidCredentials:
            return "Incorrect username or password."
        case AuthError.accountLocked(let remaining):
            return "Account locked. Try again in \(Int(remaining / 60)) minutes."
        case CryptoError.decryptionFailed:
            return "Unable to decrypt data. Contact your Administrator."
        case ServiceError.permissionDenied:
            return "You do not have permission to perform this action."
        // ... etc.
        default:
            return "An unexpected error occurred. Please try again."
        }
    }
}
```
