import Foundation

// MARK: - TimeDriftService

final class TimeDriftService {
    static let shared = TimeDriftService()

    private let maxDriftSeconds: TimeInterval = 120  // 2 minutes

    /// The last date received from a trusted external source (e.g., a successful API response).
    private var lastTrustedSync: Date?

    private init() {}

    // MARK: - Trusted Sync Recording

    /// Call this whenever the app receives a confirmed server timestamp (e.g., after login).
    func recordTrustedSync(date: Date) {
        lastTrustedSync = date
    }

    // MARK: - Time Drift Check

    /// Compares the current device clock against `lastTrustedSync`.
    ///
    /// - Returns: A tuple where `isDrifted` is `true` when the absolute difference
    ///   exceeds `maxDriftSeconds`, and `driftSeconds` is the signed delta
    ///   (positive means the device clock is ahead of the trusted time).
    ///
    /// If no trusted sync has been recorded yet the method returns `(false, 0)` so
    /// the app is not blocked before the user has authenticated at least once.
    func checkTimeDrift() -> (isDrifted: Bool, driftSeconds: TimeInterval) {
        guard let trusted = lastTrustedSync else {
            return (isDrifted: false, driftSeconds: 0)
        }
        let drift = Date().timeIntervalSince(trusted)
        return (isDrifted: abs(drift) > maxDriftSeconds, driftSeconds: drift)
    }

    // MARK: - Clock-In Time Validation

    /// Verifies that a clock-in timestamp submitted by the user is within the
    /// allowed drift window of the current device time.
    ///
    /// - Parameter submittedAt: The timestamp the user is claiming as their clock-in time.
    /// - Returns: A tuple indicating whether the submission is outside the window
    ///   and how many seconds it deviates from `Date()`.
    func validateClockInTime(_ submittedAt: Date) -> (isDrifted: Bool, driftSeconds: TimeInterval) {
        let drift = submittedAt.timeIntervalSince(Date())
        return (isDrifted: abs(drift) > maxDriftSeconds, driftSeconds: drift)
    }
}
