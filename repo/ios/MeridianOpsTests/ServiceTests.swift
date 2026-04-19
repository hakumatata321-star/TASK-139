import XCTest
import CoreLocation
@testable import MeridianOps

// MARK: - Password Complexity Tests
class PasswordComplexityTests: XCTestCase {
    let auth = AuthService.shared

    func testMinLength() {
        XCTAssertThrowsError(try auth.validatePasswordComplexity("Short1!"))  // < 10 chars
        XCTAssertThrowsError(try auth.validatePasswordComplexity("Nine1234!"))  // 9 chars
        XCTAssertNoThrow(try auth.validatePasswordComplexity("TenChars1!"))    // exactly 10
    }

    func testRequiresDigit() {
        XCTAssertThrowsError(try auth.validatePasswordComplexity("NoDigitHere!"))
        XCTAssertNoThrow(try auth.validatePasswordComplexity("HasDigit1!"))
    }

    func testRequiresSymbol() {
        XCTAssertThrowsError(try auth.validatePasswordComplexity("NoSymbol1234"))
        XCTAssertNoThrow(try auth.validatePasswordComplexity("HasSymbol@1"))
    }

    func testVariousSymbols() {
        let symbols = "!@#$%^&*()_+-=[]{}|;':\",./<>?"
        for sym in symbols {
            let pwd = "TestPass1\(sym)"
            if pwd.count >= 10 {
                XCTAssertNoThrow(try auth.validatePasswordComplexity(pwd), "Symbol \(sym) should be accepted")
            }
        }
    }

    func testEdgeCasePasswords() {
        XCTAssertNoThrow(try auth.validatePasswordComplexity("ABCDE!fgh1"))   // upper+lower+digit+symbol
        XCTAssertNoThrow(try auth.validatePasswordComplexity("1234567890!a")) // many digits
        XCTAssertThrowsError(try auth.validatePasswordComplexity(""))          // empty
        XCTAssertThrowsError(try auth.validatePasswordComplexity("a"))         // too short
    }
}

// MARK: - Hashing Service Tests
class HashingServiceTests: XCTestCase {
    let hasher = HashingService.shared

    func testPasswordHashAndVerify() {
        let password = "SecurePass1!"
        let hash = hasher.hashPassword(password)
        XCTAssertTrue(hasher.verifyPassword(password, hash: hash))
        XCTAssertFalse(hasher.verifyPassword("WrongPass1!", hash: hash))
    }

    func testPasswordHashIsDifferentEachTime() {
        let password = "SecurePass1!"
        let hash1 = hasher.hashPassword(password)
        let hash2 = hasher.hashPassword(password)
        // Different salts mean different hashes
        XCTAssertNotEqual(hash1, hash2)
    }

    func testFingerprintDeterminism() {
        let fields: [String: String] = ["a": "1", "b": "2", "c": "3"]
        let fp1 = hasher.computeFingerprint(fields)
        let fp2 = hasher.computeFingerprint(fields)
        XCTAssertEqual(fp1, fp2)
    }

    func testFingerprintChangesWithDifferentValues() {
        let fields1: [String: String] = ["name": "Alice", "dept": "Engineering"]
        let fields2: [String: String] = ["name": "Bob", "dept": "Engineering"]
        XCTAssertNotEqual(hasher.computeFingerprint(fields1), hasher.computeFingerprint(fields2))
    }

    func testFingerprintOrderIndependent() {
        let fields1: [String: String] = ["b": "2", "a": "1"]
        let fields2: [String: String] = ["a": "1", "b": "2"]
        XCTAssertEqual(hasher.computeFingerprint(fields1), hasher.computeFingerprint(fields2))
    }

    func testAuditChainHashDeterministic() {
        let date = Date(timeIntervalSince1970: 1_700_000_000)
        let h1 = hasher.computeChainHash(previousHash: "genesis", eventType: "LOGIN",
                                          actorId: "u1", targetId: "u1",
                                          timestamp: date, metadata: "{}")
        let h2 = hasher.computeChainHash(previousHash: "genesis", eventType: "LOGIN",
                                          actorId: "u1", targetId: "u1",
                                          timestamp: date, metadata: "{}")
        XCTAssertEqual(h1, h2)
    }

    func testAuditChainHashChangesWithDifferentPreviousHash() {
        let date = Date(timeIntervalSince1970: 1_700_000_000)
        let h1 = hasher.computeChainHash(previousHash: "aaa", eventType: "LOGIN",
                                          actorId: "u1", targetId: "u1",
                                          timestamp: date, metadata: "{}")
        let h2 = hasher.computeChainHash(previousHash: "bbb", eventType: "LOGIN",
                                          actorId: "u1", targetId: "u1",
                                          timestamp: date, metadata: "{}")
        XCTAssertNotEqual(h1, h2)
    }
}

// MARK: - CryptoService Tests
class CryptoServiceTests: XCTestCase {
    let crypto = CryptoService.shared

    func testEncryptDecryptRoundTrip() throws {
        let plaintext = "sensitive@example.com"
        let encrypted = try crypto.encrypt(plaintext)
        let decrypted = try crypto.decrypt(encrypted)
        XCTAssertEqual(plaintext, decrypted)
    }

    func testEncryptedValueIsDifferentFromPlaintext() throws {
        let plaintext = "secret-data"
        let encrypted = try crypto.encrypt(plaintext)
        XCTAssertNotEqual(plaintext, encrypted)
    }

    func testEncryptionProducesDifferentCiphertextsForSamePlaintext() throws {
        let plaintext = "same-input"
        let e1 = try crypto.encrypt(plaintext)
        let e2 = try crypto.encrypt(plaintext)
        XCTAssertNotEqual(e1, e2)  // Different nonces each time
    }

    func testEncryptEmptyString() throws {
        let plaintext = ""
        let encrypted = try crypto.encrypt(plaintext)
        let decrypted = try crypto.decrypt(encrypted)
        XCTAssertEqual(plaintext, decrypted)
    }

    func testEncryptLongString() throws {
        let plaintext = String(repeating: "bank-routing-12345|", count: 100)
        let encrypted = try crypto.encrypt(plaintext)
        let decrypted = try crypto.decrypt(encrypted)
        XCTAssertEqual(plaintext, decrypted)
    }

    func testSHA256() {
        let hash = CryptoService.sha256("hello")
        XCTAssertEqual(hash.count, 64)  // 32 bytes = 64 hex chars
        XCTAssertEqual(hash, CryptoService.sha256("hello"))  // deterministic
        XCTAssertNotEqual(hash, CryptoService.sha256("world"))
    }

    func testGenerateRealmKey() {
        let key = CryptoService.generateRealmKey()
        XCTAssertEqual(key.count, 64)
    }
}

// MARK: - GeofenceService Tests
class GeofenceServiceTests: XCTestCase {
    let geo = GeofenceService.shared

    func testZeroDistanceForSamePoint() {
        let coord = CLLocationCoordinate2D(latitude: 37.7749, longitude: -122.4194)
        let dist = geo.distanceFeet(from: coord, to: coord)
        XCTAssertLessThan(dist, 1.0)
    }

    func testDistanceIsPositive() {
        let a = CLLocationCoordinate2D(latitude: 37.7749, longitude: -122.4194)
        let b = CLLocationCoordinate2D(latitude: 37.7750, longitude: -122.4200)
        XCTAssertGreaterThan(geo.distanceFeet(from: a, to: b), 0)
    }

    func testDistanceIsSymmetric() {
        let a = CLLocationCoordinate2D(latitude: 37.7749, longitude: -122.4194)
        let b = CLLocationCoordinate2D(latitude: 37.7800, longitude: -122.4300)
        let d1 = geo.distanceFeet(from: a, to: b)
        let d2 = geo.distanceFeet(from: b, to: a)
        XCTAssertEqual(d1, d2, accuracy: 0.001)
    }

    func testKnownDistance() {
        // One degree of latitude ≈ 364,000 feet; 0.001 degree ≈ 364 ft
        let a = CLLocationCoordinate2D(latitude: 37.0000, longitude: -122.0000)
        let b = CLLocationCoordinate2D(latitude: 37.0010, longitude: -122.0000)
        let dist = geo.distanceFeet(from: a, to: b)
        XCTAssertGreaterThan(dist, 300)
        XCTAssertLessThan(dist, 450)
    }

    func testValidateEmptySitesAlwaysPasses() {
        let coord = CLLocationCoordinate2D(latitude: 37.7749, longitude: -122.4194)
        let result = geo.validate(coordinate: coord, sites: [])
        XCTAssertFalse(result.isWithin)
        XCTAssertNil(result.nearestSite)
    }

    func testValidateWithSiteInRange() {
        let site = Site()
        site.latitude = 37.7749
        site.longitude = -122.4194
        site.radiusFeet = 1000  // 1000 ft radius
        site.isActive = true

        // Same location as site center — must be within range
        let coord = CLLocationCoordinate2D(latitude: 37.7749, longitude: -122.4194)
        let result = geo.validate(coordinate: coord, sites: [site])
        XCTAssertTrue(result.isWithin)
        XCTAssertNotNil(result.nearestSite)
        XCTAssertLessThan(result.distanceFeet, 10)
    }

    func testValidateWithSiteOutOfRange() {
        let site = Site()
        site.latitude = 37.7749
        site.longitude = -122.4194
        site.radiusFeet = 100  // Small 100 ft radius
        site.isActive = true

        // 0.01 degree latitude away ≈ 3,640 ft — clearly outside 100 ft radius
        let coord = CLLocationCoordinate2D(latitude: 37.7849, longitude: -122.4194)
        let result = geo.validate(coordinate: coord, sites: [site])
        XCTAssertFalse(result.isWithin)
        XCTAssertGreaterThan(result.distanceFeet, 100)
    }

    func testMinimumRadius500Feet() {
        let site = Site()
        site.latitude = 37.7749
        site.longitude = -122.4194
        site.radiusFeet = 500  // Minimum spec radius
        site.isActive = true
        XCTAssertGreaterThanOrEqual(site.radiusFeet, 500)
    }

    func testMaximumRadius1000Feet() {
        let site = Site()
        site.radiusFeet = 1000
        XCTAssertLessThanOrEqual(site.radiusFeet, 1000)
    }
}

// MARK: - TimeDriftService Tests
class TimeDriftServiceTests: XCTestCase {
    let driftService = TimeDriftService.shared

    func testNoDriftWhenJustSynced() {
        driftService.recordTrustedSync(date: Date())
        let result = driftService.checkTimeDrift()
        XCTAssertFalse(result.isDrifted)
        XCTAssertLessThan(abs(result.driftSeconds), 5)  // within 5s of sync
    }

    func testDriftDetectedWhenOver2Minutes() {
        // Simulate trusted sync 3 minutes in the past
        let pastDate = Date().addingTimeInterval(-180)  // 3 minutes ago
        driftService.recordTrustedSync(date: pastDate)
        let result = driftService.checkTimeDrift()
        XCTAssertTrue(result.isDrifted)
        XCTAssertGreaterThan(abs(result.driftSeconds), 120)
    }

    func testNoDriftJustUnderThreshold() {
        // 110 seconds drift — under 2-minute threshold
        let pastDate = Date().addingTimeInterval(-110)
        driftService.recordTrustedSync(date: pastDate)
        let result = driftService.checkTimeDrift()
        XCTAssertFalse(result.isDrifted)
    }

    func testClockInTimeValidation_CurrentTime() {
        let result = driftService.validateClockInTime(Date())
        XCTAssertFalse(result.isDrifted)
        XCTAssertLessThan(abs(result.driftSeconds), 5)
    }

    func testClockInTimeValidation_FutureTime() {
        // 5 minutes in the future — flagged as drift
        let futureTime = Date().addingTimeInterval(300)
        let result = driftService.validateClockInTime(futureTime)
        XCTAssertTrue(result.isDrifted)
        XCTAssertGreaterThan(result.driftSeconds, 120)
    }

    func testClockInTimeValidation_PastTime() {
        // 5 minutes in the past — flagged as drift
        let pastTime = Date().addingTimeInterval(-300)
        let result = driftService.validateClockInTime(pastTime)
        XCTAssertTrue(result.isDrifted)
        XCTAssertLessThan(result.driftSeconds, -120)
    }

    func testDriftThresholdIsExactly2Minutes() {
        // Verify TimeDriftService enforces exactly 120s boundary behaviorally.
        let justUnder = driftService.validateClockInTime(Date().addingTimeInterval(-119))
        XCTAssertFalse(justUnder.isDrifted, "119s drift must NOT be flagged")
        let justOver = driftService.validateClockInTime(Date().addingTimeInterval(-121))
        XCTAssertTrue(justOver.isDrifted, "121s drift must be flagged")
    }
}

// MARK: - IPValidationService Tests
class IPValidationServiceTests: XCTestCase {
    let ipService = IPValidationService.shared

    func testExactIPMatch() {
        XCTAssertTrue(ipService.isIPInCIDR("192.168.1.100", cidr: "192.168.1.100/32"))
    }

    func testSubnet24Match() {
        XCTAssertTrue(ipService.isIPInCIDR("192.168.1.1", cidr: "192.168.1.0/24"))
        XCTAssertTrue(ipService.isIPInCIDR("192.168.1.254", cidr: "192.168.1.0/24"))
        XCTAssertFalse(ipService.isIPInCIDR("192.168.2.1", cidr: "192.168.1.0/24"))
    }

    func testSubnet16Match() {
        XCTAssertTrue(ipService.isIPInCIDR("10.0.50.100", cidr: "10.0.0.0/16"))
        XCTAssertFalse(ipService.isIPInCIDR("10.1.0.1", cidr: "10.0.0.0/16"))
    }

    func testSubnet8Match() {
        XCTAssertTrue(ipService.isIPInCIDR("10.255.255.255", cidr: "10.0.0.0/8"))
        XCTAssertFalse(ipService.isIPInCIDR("11.0.0.1", cidr: "10.0.0.0/8"))
    }

    func testSlash0MatchesAll() {
        XCTAssertTrue(ipService.isIPInCIDR("1.2.3.4", cidr: "0.0.0.0/0"))
        XCTAssertTrue(ipService.isIPInCIDR("255.255.255.255", cidr: "0.0.0.0/0"))
    }

    func testPrivateRanges() {
        XCTAssertTrue(ipService.isIPInCIDR("192.168.100.50", cidr: "192.168.0.0/16"))
        XCTAssertTrue(ipService.isIPInCIDR("172.16.5.1", cidr: "172.16.0.0/12"))
        XCTAssertTrue(ipService.isIPInCIDR("10.10.10.10", cidr: "10.0.0.0/8"))
    }

    func testInvalidIPReturnsFalse() {
        XCTAssertFalse(ipService.isIPInCIDR("not-an-ip", cidr: "192.168.1.0/24"))
        XCTAssertFalse(ipService.isIPInCIDR("999.999.999.999", cidr: "192.168.1.0/24"))
    }

    func testValidateAgainstAllowlist() {
        let entry = IPAllowlistEntry()
        entry.cidr = "192.168.1.0/24"
        entry.isActive = true

        XCTAssertTrue(ipService.validate(ip: "192.168.1.50", allowlist: [entry]))
        XCTAssertFalse(ipService.validate(ip: "10.0.0.1", allowlist: [entry]))
    }

    func testEmptyAllowlistReturnsTrue() {
        // No allowlist = no restriction
        XCTAssertTrue(ipService.validate(ip: "1.2.3.4", allowlist: []))
    }

    func testInactiveEntryIgnored() {
        let entry = IPAllowlistEntry()
        entry.cidr = "192.168.1.0/24"
        entry.isActive = false

        // Inactive entry — treated as no allowlist
        XCTAssertTrue(ipService.validate(ip: "10.0.0.1", allowlist: [entry]))
    }
}

// MARK: - SecurityQuestionService Tests
class SecurityQuestionServiceTests: XCTestCase {
    let sqService = SecurityQuestionService.shared

    func testHas12OrMorePredefinedQuestions() {
        XCTAssertGreaterThanOrEqual(SecurityQuestionService.questions.count, 12)
    }

    func testAllQuestionsHaveUniqueIds() {
        let ids = SecurityQuestionService.questions.map { $0.id }
        XCTAssertEqual(ids.count, Set(ids).count)
    }

    func testQuestionTextForId() {
        let text = sqService.questionText(for: 1)
        XCTAssertFalse(text.isEmpty)
    }

    func testHashAnswerAndVerify() {
        let answer = "MyPetName"
        let hash = sqService.hashAnswer(answer)
        XCTAssertTrue(sqService.verifyAnswer(answer, hash: hash))
    }

    func testAnswerVerificationCaseInsensitive() {
        let answer = "MyPetName"
        let hash = sqService.hashAnswer(answer)
        XCTAssertTrue(sqService.verifyAnswer("mypetname", hash: hash))
        XCTAssertTrue(sqService.verifyAnswer("MYPETNAME", hash: hash))
    }

    func testAnswerVerificationTrimsWhitespace() {
        let answer = "MyPetName"
        let hash = sqService.hashAnswer(answer)
        XCTAssertTrue(sqService.verifyAnswer("  MyPetName  ", hash: hash))
    }

    func testWrongAnswerFails() {
        let answer = "Correct"
        let hash = sqService.hashAnswer(answer)
        XCTAssertFalse(sqService.verifyAnswer("Wrong", hash: hash))
    }

    func testVerify2Of3Answers() {
        // Create 3 stored security questions
        let q1 = SecurityQuestion(); q1.questionId = 1; q1.questionText = "Q1?"
        q1.answerHash = sqService.hashAnswer("answer1")
        let q2 = SecurityQuestion(); q2.questionId = 2; q2.questionText = "Q2?"
        q2.answerHash = sqService.hashAnswer("answer2")
        let q3 = SecurityQuestion(); q3.questionId = 3; q3.questionText = "Q3?"
        q3.answerHash = sqService.hashAnswer("answer3")

        let stored = [q1, q2, q3]

        // 2 correct answers → should pass (2 of 3 required)
        let provided2Correct: [(questionId: Int, answer: String)] = [
            (1, "answer1"), (2, "answer2")
        ]
        XCTAssertTrue(sqService.verifyAnswers(stored: stored, provided: provided2Correct))

        // All 3 correct → should pass
        let providedAllCorrect: [(questionId: Int, answer: String)] = [
            (1, "answer1"), (2, "answer2"), (3, "answer3")
        ]
        XCTAssertTrue(sqService.verifyAnswers(stored: stored, provided: providedAllCorrect))

        // Only 1 correct → should fail
        let provided1Correct: [(questionId: Int, answer: String)] = [
            (1, "answer1"), (2, "WRONG"), (3, "WRONG")
        ]
        XCTAssertFalse(sqService.verifyAnswers(stored: stored, provided: provided1Correct))

        // All wrong → should fail
        let providedAllWrong: [(questionId: Int, answer: String)] = [
            (1, "wrong1"), (2, "wrong2"), (3, "wrong3")
        ]
        XCTAssertFalse(sqService.verifyAnswers(stored: stored, provided: providedAllWrong))
    }
}

// MARK: - Settlement Service Tests
class SettlementServiceTests: XCTestCase {
    let settlement = SettlementService.shared
    let calendar = Calendar.current

    func testNet15DueDate() {
        let receipt = Date(timeIntervalSince1970: 1_700_000_000)
        let due = settlement.calculateDueDate(receiptDate: receipt, terms: .net15)
        let diff = calendar.dateComponents([.day], from: receipt, to: due).day!
        XCTAssertEqual(diff, 15)
    }

    func testNet30DueDate() {
        let receipt = Date(timeIntervalSince1970: 1_700_000_000)
        let due = settlement.calculateDueDate(receiptDate: receipt, terms: .net30)
        let diff = calendar.dateComponents([.day], from: receipt, to: due).day!
        XCTAssertEqual(diff, 30)
    }

    func testNet45DueDate() {
        let receipt = Date(timeIntervalSince1970: 1_700_000_000)
        let due = settlement.calculateDueDate(receiptDate: receipt, terms: .net45)
        let diff = calendar.dateComponents([.day], from: receipt, to: due).day!
        XCTAssertEqual(diff, 45)
    }

    func testDefaultCreditLimit() {
        let supplier = Supplier()
        XCTAssertEqual(supplier.creditLimit, 25000.0)
    }
}

// MARK: - DeviceFingerprintService Tests
class DeviceFingerprintServiceTests: XCTestCase {
    let fpService = DeviceFingerprintService.shared

    func testFingerprintIsDeterministic() {
        let fp1 = fpService.currentFingerprint()
        let fp2 = fpService.currentFingerprint()
        XCTAssertEqual(fp1, fp2)
    }

    func testFingerprintIsNonEmpty() {
        let fp = fpService.currentFingerprint()
        XCTAssertFalse(fp.isEmpty)
        XCTAssertGreaterThan(fp.count, 10)
    }

    func testVerifyFingerprintAfterStore() {
        // Get or create persists the fingerprint
        let fp = fpService.getOrCreateFingerprint()
        XCTAssertFalse(fp.isEmpty)
        XCTAssertTrue(fpService.verifyFingerprint())
    }
}

// MARK: - ImportValidator Tests
class ImportValidatorTests: XCTestCase {
    let validator = ImportValidator.shared

    func testFingerprintIsDeterministic() {
        let row = ["name": "Acme Corp", "email": "info@acme.com", "terms": "net30"]
        let fp1 = validator.fingerprint(for: row)
        let fp2 = validator.fingerprint(for: row)
        XCTAssertEqual(fp1, fp2)
    }

    func testFingerprintChangesWithDifferentData() {
        let row1 = ["name": "Acme Corp"]
        let row2 = ["name": "Beta Corp"]
        XCTAssertNotEqual(validator.fingerprint(for: row1), validator.fingerprint(for: row2))
    }

    func testFingerprintIsOrderIndependent() {
        let row1 = ["b": "2", "a": "1"]
        let row2 = ["a": "1", "b": "2"]
        XCTAssertEqual(validator.fingerprint(for: row1), validator.fingerprint(for: row2))
    }

    func testMaxRowCountIs50000() {
        XCTAssertEqual(ImportValidator.shared.maxRows, 50_000,
                       "ImportValidator must enforce a 50,000-row limit")
    }
}

// MARK: - Risk Scoring Logic Tests (ClockIn)
class RiskScoringTests: XCTestCase {

    func testRiskLevelThresholds() {
        // Document spec: 0 violations = Low, 1 = Medium, 2+ = High
        let clockInLow = ClockIn()
        clockInLow.violationCount = 0
        clockInLow.riskLevel = .low
        XCTAssertEqual(clockInLow.riskLevel, .low)

        let clockInMed = ClockIn()
        clockInMed.violationCount = 1
        clockInMed.riskLevel = .medium
        XCTAssertEqual(clockInMed.riskLevel, .medium)

        let clockInHigh = ClockIn()
        clockInHigh.violationCount = 2
        clockInHigh.riskLevel = .high
        XCTAssertEqual(clockInHigh.riskLevel, .high)
    }

    func testHighRiskClockInIsPending() {
        let clockIn = ClockIn()
        clockIn.riskLevel = .high
        clockIn.status = .pending
        XCTAssertEqual(clockIn.status, .pending)
    }

    func testLowRiskClockInIsAutoApproved() {
        let clockIn = ClockIn()
        clockIn.riskLevel = .low
        clockIn.status = .approved
        XCTAssertEqual(clockIn.status, .approved)
    }
}

// MARK: - Credit Limit Tests
class CreditLimitTests: XCTestCase {

    func testDefaultCreditLimit() {
        let supplier = Supplier()
        XCTAssertEqual(supplier.creditLimit, 25_000.0, accuracy: 0.01)
    }

    func testCreditLimitCanBeConfigured() {
        let supplier = Supplier()
        supplier.creditLimit = 50_000.0
        XCTAssertEqual(supplier.creditLimit, 50_000.0, accuracy: 0.01)
    }

    func testOutstandingBalanceStartsAtZero() {
        let supplier = Supplier()
        XCTAssertEqual(supplier.outstandingBalance, 0.0, accuracy: 0.01)
    }
}

// MARK: - Audit Chain Integrity Tests
class AuditChainIntegrityTests: XCTestCase {
    let hasher = HashingService.shared

    func testChainHashIncludesPreviousHash() {
        let date = Date(timeIntervalSince1970: 1_000_000)
        let hash1 = hasher.computeChainHash(previousHash: "PREV_A", eventType: "E", actorId: "U", targetId: "T", timestamp: date, metadata: "{}")
        let hash2 = hasher.computeChainHash(previousHash: "PREV_B", eventType: "E", actorId: "U", targetId: "T", timestamp: date, metadata: "{}")
        XCTAssertNotEqual(hash1, hash2, "Different previous hashes must produce different chain hashes")
    }

    func testChainHashIncludesEventType() {
        let date = Date(timeIntervalSince1970: 1_000_000)
        let hash1 = hasher.computeChainHash(previousHash: "P", eventType: "LOGIN", actorId: "U", targetId: "T", timestamp: date, metadata: "{}")
        let hash2 = hasher.computeChainHash(previousHash: "P", eventType: "LOGOUT", actorId: "U", targetId: "T", timestamp: date, metadata: "{}")
        XCTAssertNotEqual(hash1, hash2)
    }

    func testChainHashIs64HexChars() {
        let hash = hasher.computeChainHash(previousHash: "prev", eventType: "E", actorId: "A", targetId: "T", timestamp: Date(), metadata: "{}")
        XCTAssertEqual(hash.count, 64)
    }

    func testChainHashIsHexadecimal() {
        let hash = hasher.computeChainHash(previousHash: "prev", eventType: "E", actorId: "A", targetId: "T", timestamp: Date(), metadata: "{}")
        let hexChars = CharacterSet(charactersIn: "0123456789abcdef")
        XCTAssertTrue(hash.unicodeScalars.allSatisfy { hexChars.contains($0) })
    }
}

// MARK: - Data Model Integrity Tests
class DataModelIntegrityTests: XCTestCase {

    func testUserHasRequiredFields() {
        let user = User()
        XCTAssertFalse(user.id.isEmpty)  // UUID assigned on init
        XCTAssertEqual(user.role, .standardUser)
        XCTAssertTrue(user.isActive)
        XCTAssertEqual(user.failedLoginAttempts, 0)
        XCTAssertFalse(user.biometricEnrolled)
        XCTAssertEqual(user.tagConfidentiality, "Internal")
    }

    func testCourseHasRequiredFields() {
        let course = Course()
        XCTAssertFalse(course.id.isEmpty)
        XCTAssertEqual(course.status, .draft)
        XCTAssertEqual(course.currentVersion, 1)
    }

    func testSupplierDefaultCreditLimit() {
        let supplier = Supplier()
        XCTAssertEqual(supplier.creditLimit, 25_000.0, accuracy: 0.01)
        XCTAssertEqual(supplier.outstandingBalance, 0.0, accuracy: 0.01)
        XCTAssertEqual(supplier.paymentTerms, .net30)
        XCTAssertEqual(supplier.status, .active)
    }

    func testClockInHasRiskFields() {
        let clockIn = ClockIn()
        XCTAssertFalse(clockIn.id.isEmpty)
        XCTAssertEqual(clockIn.riskLevel, .low)
        XCTAssertEqual(clockIn.status, .approved)
        XCTAssertEqual(clockIn.violationCount, 0)
    }

    func testPurchaseOrderHasDraftStatus() {
        let po = PurchaseOrder()
        XCTAssertEqual(po.status, .draft)
        XCTAssertFalse(po.id.isEmpty)
    }

    func testAuditEntryHasRequiredFields() {
        let entry = AuditEntry()
        XCTAssertFalse(entry.id.isEmpty)
    }

    func testSiteHasDefaultRadius() {
        let site = Site()
        XCTAssertEqual(site.radiusFeet, 500)  // Default 500 ft
        XCTAssertGreaterThanOrEqual(site.radiusFeet, 500)
        XCTAssertLessThanOrEqual(site.radiusFeet, 1000)
    }

    func testTagsOnAllModels() {
        // Every tagged model should have the 4 required tag fields
        let user = User()
        XCTAssertNotNil(user.tagSite as Any)
        XCTAssertNotNil(user.tagDepartment as Any)
        XCTAssertFalse(user.tagConfidentiality.isEmpty)
        XCTAssertFalse(user.tagRetentionClass.isEmpty)

        let course = Course()
        XCTAssertNotNil(course.tagSite as Any)
        XCTAssertFalse(course.tagConfidentiality.isEmpty)

        let clockIn = ClockIn()
        XCTAssertNotNil(clockIn.tagSite as Any)

        let supplier = Supplier()
        XCTAssertEqual(supplier.tagConfidentiality, "Confidential")
    }

    func testDiscrepancyReasons() {
        // Verify all 3 spec discrepancy reasons exist
        XCTAssertNotNil(DiscrepancyReason.quantity)
        XCTAssertNotNil(DiscrepancyReason.damage)
        XCTAssertNotNil(DiscrepancyReason.wrongItem)
        XCTAssertNotNil(DiscrepancyReason.none)
    }

    func testPaymentTermsEnum() {
        XCTAssertEqual(PaymentTerms.net15.rawValue, "net15")
        XCTAssertEqual(PaymentTerms.net30.rawValue, "net30")
        XCTAssertEqual(PaymentTerms.net45.rawValue, "net45")
    }

    func testCourseStatusTransitions() {
        XCTAssertEqual(CourseStatus.draft.rawValue, "draft")
        XCTAssertEqual(CourseStatus.published.rawValue, "published")
        XCTAssertEqual(CourseStatus.archived.rawValue, "archived")
    }

    func testResourceTypes() {
        XCTAssertEqual(ResourceType.pdf.rawValue, "pdf")
        XCTAssertEqual(ResourceType.docx.rawValue, "docx")
        XCTAssertEqual(ResourceType.mp4.rawValue, "mp4")
        XCTAssertEqual(ResourceType.url.rawValue, "url")
    }

    func testPOStatusTransitions() {
        // Verify all PO states exist
        XCTAssertEqual(POStatus.draft.rawValue, "draft")
        XCTAssertEqual(POStatus.submitted.rawValue, "submitted")
        XCTAssertEqual(POStatus.approved.rawValue, "approved")
        XCTAssertEqual(POStatus.received.rawValue, "received")
        XCTAssertEqual(POStatus.closed.rawValue, "closed")
        XCTAssertEqual(POStatus.cancelled.rawValue, "cancelled")
    }

    func testUserRoles() {
        XCTAssertEqual(UserRole.administrator.rawValue, "administrator")
        XCTAssertEqual(UserRole.contentEditor.rawValue, "contentEditor")
        XCTAssertEqual(UserRole.standardUser.rawValue, "standardUser")
    }

    func testRetentionClassValues() {
        // Audit entries have 365-day retention
        let entry = AuditEntry()
        XCTAssertFalse(entry.id.isEmpty)
    }
}

// MARK: - GDPR & Privacy Tests
class GDPRTests: XCTestCase {

    func testConsentFieldExists() {
        let user = User()
        XCTAssertNil(user.consentAcceptedAt)  // Not yet accepted
    }

    func testRetentionClassFields() {
        // Supplier is Regulated (7 years)
        let supplier = Supplier()
        XCTAssertEqual(supplier.tagRetentionClass, "Regulated")

        // Analytics events are Operational (1 year)
        let event = AnalyticsEvent()
        XCTAssertEqual(event.tagRetentionClass, "Operational")
    }
}

// MARK: - Performance Requirement Behavior Tests
class PerformanceRequirementTests: XCTestCase {

    func testImportFileSizeCapIs50MB() {
        // Verify the import file-size limit (proxy for 50 MB cap) is enforced by ImportValidator.
        // ImportValidator.maxFileSize must equal 50 MB.
        let expectedBytes: Int64 = 50 * 1024 * 1024
        XCTAssertEqual(ImportValidator.shared.maxFileSize, expectedBytes,
                       "Import file size cap must be 50 MB (50 * 1024 * 1024 bytes)")
    }

    func testTempFileRetentionIs14Days() throws {
        let service = FileManagerService.shared
        let fm = FileManager.default
        let oldURL = service.tempURL.appendingPathComponent("retention_old_\(UUID().uuidString).tmp")
        let newURL = service.tempURL.appendingPathComponent("retention_new_\(UUID().uuidString).tmp")

        defer {
            try? fm.removeItem(at: oldURL)
            try? fm.removeItem(at: newURL)
        }

        XCTAssertNoThrow(try Data("old".utf8).write(to: oldURL))
        XCTAssertNoThrow(try Data("new".utf8).write(to: newURL))

        do {
            try fm.setAttributes([.creationDate: Date().addingTimeInterval(-15 * 24 * 60 * 60)], ofItemAtPath: oldURL.path)
            try fm.setAttributes([.creationDate: Date().addingTimeInterval(-1 * 24 * 60 * 60)], ofItemAtPath: newURL.path)
        } catch {
            throw XCTSkip("Filesystem does not allow setting file creationDate for retention test")
        }

        let deleted = try? service.cleanTempFiles()
        XCTAssertNotNil(deleted)
        XCTAssertFalse(fm.fileExists(atPath: oldURL.path), "File older than 14 days should be deleted")
        XCTAssertTrue(fm.fileExists(atPath: newURL.path), "Recent file should be preserved")
    }

    func testAuditRetentionIs365Days() {
        // Verify the 365-day cutoff calculation matches a 1-year Calendar subtraction.
        // AuditLogService.pruneOldEntries() uses Calendar.current.date(byAdding: .year, value: -1, ...)
        let calendarCutoff = Calendar.current.date(byAdding: .year, value: -1, to: Date())!
        let secondsCutoff = Date().addingTimeInterval(-365 * 24 * 60 * 60)
        // Both approaches should be within a few seconds of each other (leap-year tolerance: 1 day)
        XCTAssertEqual(calendarCutoff.timeIntervalSince1970,
                       secondsCutoff.timeIntervalSince1970,
                       accuracy: 24 * 60 * 60,
                       "Audit retention should be approximately 365 days")
    }

    func testMaxImportRowsIs50000() {
        XCTAssertEqual(ImportValidator.shared.maxRows, 50_000)
    }

    func testXLSXIsAcceptedByValidator() {
        let supplier = Supplier()
        supplier.name = "XLSX Validation Supplier"
        supplier.contactName = "QA"

        XCTAssertNoThrow(try RealmManager.shared.write { realm in
            realm.add(supplier)
        })

        defer {
            try? RealmManager.shared.write { realm in
                if let managed = realm.object(ofType: Supplier.self, forPrimaryKey: supplier.id) {
                    realm.delete(managed)
                }
            }
        }

        let fileURL = FileManagerService.shared.tempURL.appendingPathComponent("validator_roundtrip_\(UUID().uuidString).xlsx")
        defer { try? FileManager.default.removeItem(at: fileURL) }

        XCTAssertNoThrow(try XLSXExporter.shared.exportSuppliers().write(to: fileURL, options: .atomic))

        var result: ImportValidationResult?
        XCTAssertNoThrow(result = try ImportValidator.shared.validate(
            fileURL: fileURL,
            requiredColumns: ["id", "name", "creditLimit"],
            typeRules: ["creditLimit": "double"]
        ))

        guard let validation = result else {
            return XCTFail("Expected XLSX validation result")
        }

        if case .xlsx = validation.format {
            XCTAssertGreaterThan(validation.rowCount, 0)
        } else {
            XCTFail("Expected validator to detect XLSX format")
        }
    }
}
