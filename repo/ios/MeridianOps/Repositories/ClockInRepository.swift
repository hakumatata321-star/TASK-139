import Foundation
import CoreLocation
import RealmSwift
import RxSwift

// MARK: - ClockIn Errors

enum ClockInRepositoryError: Error, LocalizedError {
    case notFound(String)
    case alreadyReviewed(String)
    case invalidStatusTransition(String)

    var errorDescription: String? {
        switch self {
        case .notFound(let id):
            return "ClockIn not found: \(id)"
        case .alreadyReviewed(let id):
            return "ClockIn \(id) has already been reviewed."
        case .invalidStatusTransition(let detail):
            return "Invalid clock-in status transition: \(detail)"
        }
    }
}

// MARK: - ClockInRepository

final class ClockInRepository {

    static let shared = ClockInRepository()

    private let realmManager  = RealmManager.shared
    private let geofence      = GeofenceService.shared
    private let ipValidation  = IPValidationService.shared
    private let fingerprint   = DeviceFingerprintService.shared
    private let timeDrift     = TimeDriftService.shared
    private let auditLog      = AuditLogService.shared

    private init() {}

    // MARK: - Submit Clock-In with Full Risk Assessment

    /// Performs geofence, IP allowlist, device fingerprint, and time-drift checks,
    /// computes a risk level, and persists the new ClockIn record.
    ///
    /// - Risk levels:
    ///   - low:    0 violations
    ///   - medium: 1 violation
    ///   - high:   2+ violations → status set to .pending for manager review
    func submit(userId: String,
                coordinate: CLLocationCoordinate2D,
                deviceIP: String?) throws -> ClockIn {

        let realm = realmManager.realm

        // --- Geofence check ---
        let sites = Array(realm.objects(Site.self).filter("isActive == true"))
        let geoResult = geofence.validate(coordinate: coordinate, sites: sites)
        let isWithinGeofence = geoResult.isWithin
        let nearestSiteId    = geoResult.nearestSite?.id ?? ""

        // --- IP allowlist check ---
        let effectiveIP      = deviceIP ?? ipValidation.currentIPAddress() ?? ""
        let allowlistEntries = Array(realm.objects(IPAllowlistEntry.self).filter("isActive == true"))
        let isIPAllowed      = effectiveIP.isEmpty
            ? false
            : ipValidation.validate(ip: effectiveIP, allowlist: allowlistEntries)

        // --- Device fingerprint check ---
        let isFingerprintMatch = fingerprint.verifyFingerprint()
        let currentFingerprint = fingerprint.getOrCreateFingerprint()

        // --- Time drift check ---
        let driftResult        = timeDrift.checkTimeDrift()
        let isDriftFlagged     = driftResult.isDrifted
        let driftSeconds       = driftResult.driftSeconds

        // --- Risk scoring ---
        var violations = 0
        if !isWithinGeofence    { violations += 1 }
        if !isIPAllowed         { violations += 1 }
        if !isFingerprintMatch  { violations += 1 }
        if isDriftFlagged       { violations += 1 }

        let riskLevel: RiskLevel
        let status: ClockInStatus
        switch violations {
        case 0:
            riskLevel = .low
            status    = .approved
        case 1:
            riskLevel = .medium
            status    = .approved
        default:
            riskLevel = .high
            status    = .pending
        }

        // --- Persist ---
        let clockIn = ClockIn()
        clockIn.id                  = UUID().uuidString
        clockIn.userId              = userId
        clockIn.submittedAt         = Date()
        clockIn.latitude            = coordinate.latitude
        clockIn.longitude           = coordinate.longitude
        clockIn.deviceFingerprint   = currentFingerprint
        clockIn.deviceIP            = effectiveIP
        clockIn.geofenceResult      = isWithinGeofence
        clockIn.ipAllowlistResult   = isIPAllowed
        clockIn.fingerprintMatch    = isFingerprintMatch
        clockIn.timeDriftSeconds    = driftSeconds
        clockIn.timeDriftFlagged    = isDriftFlagged
        clockIn.violationCount      = violations
        clockIn.riskLevel           = riskLevel
        clockIn.status              = status
        clockIn.siteId              = nearestSiteId

        try realmManager.write { realm in
            realm.add(clockIn)
        }

        try auditLog.log(
            eventType:  "clockin_submitted",
            actorId:    userId,
            targetId:   clockIn.id,
            targetType: "ClockIn",
            metadata:   [
                "riskLevel":       riskLevel.rawValue,
                "status":          status.rawValue,
                "violations":      String(violations),
                "geofence":        String(isWithinGeofence),
                "ipAllowed":       String(isIPAllowed),
                "fingerprintOK":   String(isFingerprintMatch),
                "timeDriftFlagged": String(isDriftFlagged),
                "siteId":          nearestSiteId
            ]
        )

        return clockIn
    }

    // MARK: - History

    /// Returns clock-in records for a user, optionally filtered by a date range.
    func getHistory(userId: String, from: Date?, to: Date?) -> [ClockIn] {
        var results = realmManager.objects(ClockIn.self)
            .filter("userId == %@", userId)

        if let start = from {
            results = results.filter("submittedAt >= %@", start)
        }
        if let end = to {
            results = results.filter("submittedAt <= %@", end)
        }

        return Array(results.sorted(byKeyPath: "submittedAt", ascending: false))
    }

    // MARK: - Review Queue (admin)

    /// Returns all clock-in records currently awaiting manager review.
    func getPendingReviews() -> [ClockIn] {
        return Array(
            realmManager.objects(ClockIn.self)
                .filter("status == %@", ClockInStatus.pending.rawValue)
                .sorted(byKeyPath: "submittedAt", ascending: true)
        )
    }

    // MARK: - Review

    /// Approves a pending clock-in, recording the reviewer and notes.
    func approve(_ clockInId: String, reviewerId: String, notes: String) throws {
        guard let clockIn = realmManager.realm.objects(ClockIn.self)
            .filter("id == %@", clockInId).first else {
            throw ClockInRepositoryError.notFound(clockInId)
        }
        guard clockIn.status == .pending else {
            throw ClockInRepositoryError.alreadyReviewed(clockInId)
        }

        try realmManager.write { _ in
            clockIn.status      = .approved
            clockIn.reviewerId  = reviewerId
            clockIn.reviewNotes = notes
            clockIn.reviewedAt  = Date()
        }

        try auditLog.log(
            eventType:  "clockin_approved",
            actorId:    reviewerId,
            targetId:   clockInId,
            targetType: "ClockIn",
            metadata:   ["notes": notes]
        )
    }

    /// Rejects a pending clock-in, recording the reviewer and notes.
    func reject(_ clockInId: String, reviewerId: String, notes: String) throws {
        guard let clockIn = realmManager.realm.objects(ClockIn.self)
            .filter("id == %@", clockInId).first else {
            throw ClockInRepositoryError.notFound(clockInId)
        }
        guard clockIn.status == .pending else {
            throw ClockInRepositoryError.alreadyReviewed(clockInId)
        }

        try realmManager.write { _ in
            clockIn.status      = .rejected
            clockIn.reviewerId  = reviewerId
            clockIn.reviewNotes = notes
            clockIn.reviewedAt  = Date()
        }

        try auditLog.log(
            eventType:  "clockin_rejected",
            actorId:    reviewerId,
            targetId:   clockInId,
            targetType: "ClockIn",
            metadata:   ["notes": notes]
        )
    }

    // MARK: - Analytics Helper

    /// Returns the count of clock-ins submitted on each calendar date within the range.
    /// Dates with zero submissions are omitted from the result.
    func countByDate(from: Date, to: Date) -> [(date: Date, count: Int)] {
        let records = Array(
            realmManager.objects(ClockIn.self)
                .filter("submittedAt >= %@ AND submittedAt <= %@", from, to)
                .sorted(byKeyPath: "submittedAt", ascending: true)
        )

        let calendar = Calendar.current
        var buckets: [Date: Int] = [:]

        for record in records {
            let day = calendar.startOfDay(for: record.submittedAt)
            buckets[day, default: 0] += 1
        }

        return buckets.sorted { $0.key < $1.key }.map { (date: $0.key, count: $0.value) }
    }

    // MARK: - Reactive

    /// Emits the current pending-review list and updates on any Realm change.
    func observePendingReviews() -> Observable<[ClockIn]> {
        return Observable.create { [weak self] observer in
            guard let self = self else {
                observer.onCompleted()
                return Disposables.create()
            }

            let results = self.realmManager.objects(ClockIn.self)
                .filter("status == %@", ClockInStatus.pending.rawValue)
                .sorted(byKeyPath: "submittedAt", ascending: true)

            let token = results.observe { change in
                switch change {
                case .initial(let collection):
                    observer.onNext(Array(collection))
                case .update(let collection, _, _, _):
                    observer.onNext(Array(collection))
                case .error(let error):
                    observer.onError(error)
                }
            }

            return Disposables.create { token.invalidate() }
        }
    }
}
