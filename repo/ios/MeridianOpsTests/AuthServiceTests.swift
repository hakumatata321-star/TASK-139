import XCTest
import CoreLocation
@testable import MeridianOps

class AuthServiceTests: XCTestCase {
    var authService: AuthService!

    override func setUp() {
        super.setUp()
        authService = AuthService.shared
    }

    func testPasswordComplexityValidation() {
        // Too short
        XCTAssertThrowsError(try authService.validatePasswordComplexity("Short1!"))
        // No digit
        XCTAssertThrowsError(try authService.validatePasswordComplexity("NoDigitHere!"))
        // No symbol
        XCTAssertThrowsError(try authService.validatePasswordComplexity("NoSymbol123"))
        // Valid
        XCTAssertNoThrow(try authService.validatePasswordComplexity("ValidPass1!"))
        XCTAssertNoThrow(try authService.validatePasswordComplexity("AnotherValid@2"))
    }

    func testHashingService() {
        let hashingService = HashingService.shared
        let password = "TestPassword1!"

        // New hashes must use bcrypt (v2: prefix)
        let hash = hashingService.hashPassword(password)
        XCTAssertTrue(hash.hasPrefix("v2:"), "New hashes must use bcrypt (v2: prefix), got: \(hash.prefix(10))")
        XCTAssertTrue(hashingService.verifyPassword(password, hash: hash))
        XCTAssertFalse(hashingService.verifyPassword("WrongPassword", hash: hash))

        // Legacy v1 (PBKDF2) hashes must still verify correctly during migration window
        let legacyHash = hashingService.hashLegacyPBKDF2(password)
        XCTAssertTrue(legacyHash.hasPrefix("v1:"), "Legacy hash must have v1: prefix")
        XCTAssertTrue(hashingService.verifyPassword(password, hash: legacyHash),
                      "Legacy PBKDF2 hash must still verify during migration window")
        XCTAssertFalse(hashingService.verifyPassword("WrongPassword", hash: legacyHash))
    }

    func testFingerprintComputation() {
        let hashingService = HashingService.shared
        let fields: [String: String] = ["name": "test", "email": "test@example.com"]
        let fingerprint1 = hashingService.computeFingerprint(fields)
        let fingerprint2 = hashingService.computeFingerprint(fields)
        XCTAssertEqual(fingerprint1, fingerprint2)

        let differentFields: [String: String] = ["name": "other", "email": "test@example.com"]
        let fingerprint3 = hashingService.computeFingerprint(differentFields)
        XCTAssertNotEqual(fingerprint1, fingerprint3)
    }

    func testCryptoService() throws {
        let crypto = CryptoService.shared
        let plaintext = "sensitive@email.com"
        let encrypted = try crypto.encrypt(plaintext)
        let decrypted = try crypto.decrypt(encrypted)
        XCTAssertEqual(plaintext, decrypted)
        XCTAssertNotEqual(plaintext, encrypted)
    }

    func testSecurityQuestionVerification() {
        let service = SecurityQuestionService.shared
        let answer = "My Answer"
        let hash = service.hashAnswer(answer)
        XCTAssertTrue(service.verifyAnswer(answer, hash: hash))
        XCTAssertTrue(service.verifyAnswer("my answer", hash: hash))  // case-insensitive
        XCTAssertFalse(service.verifyAnswer("Wrong Answer", hash: hash))
    }

    func testTimeDriftService() {
        let service = TimeDriftService.shared
        let now = Date()
        service.recordTrustedSync(date: now)
        let result = service.checkTimeDrift()
        XCTAssertFalse(result.isDrifted)  // Just synced, no drift
    }

    func testGeofenceService() {
        let service = GeofenceService.shared
        // Two coordinates 100 feet apart should be about 30 meters apart
        let coord1 = CLLocationCoordinate2D(latitude: 37.7749, longitude: -122.4194)
        let coord2 = CLLocationCoordinate2D(latitude: 37.7750, longitude: -122.4194)
        let distFeet = service.distanceFeet(from: coord1, to: coord2)
        XCTAssertGreaterThan(distFeet, 0)
        XCTAssertLessThan(distFeet, 1000)
    }

    func testIPCIDRValidation() {
        let service = IPValidationService.shared
        XCTAssertTrue(service.isIPInCIDR("192.168.1.100", cidr: "192.168.1.0/24"))
        XCTAssertTrue(service.isIPInCIDR("192.168.1.1", cidr: "192.168.1.0/24"))
        XCTAssertFalse(service.isIPInCIDR("192.168.2.100", cidr: "192.168.1.0/24"))
        XCTAssertTrue(service.isIPInCIDR("10.0.0.50", cidr: "10.0.0.0/8"))
        XCTAssertFalse(service.isIPInCIDR("192.168.1.100", cidr: "192.168.2.0/24"))
    }

    func testAuditChainHash() {
        let service = HashingService.shared
        let hash1 = service.computeChainHash(
            previousHash: "genesis",
            eventType: "LOGIN",
            actorId: "user1",
            targetId: "user1",
            timestamp: Date(timeIntervalSince1970: 1000000),
            metadata: "{}"
        )
        let hash2 = service.computeChainHash(
            previousHash: "genesis",
            eventType: "LOGIN",
            actorId: "user1",
            targetId: "user1",
            timestamp: Date(timeIntervalSince1970: 1000000),
            metadata: "{}"
        )
        XCTAssertEqual(hash1, hash2)  // Same inputs = same hash (deterministic)

        let hash3 = service.computeChainHash(
            previousHash: "different",
            eventType: "LOGIN",
            actorId: "user1",
            targetId: "user1",
            timestamp: Date(timeIntervalSince1970: 1000000),
            metadata: "{}"
        )
        XCTAssertNotEqual(hash1, hash3)  // Different previous hash = different result
    }
}
