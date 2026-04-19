import Foundation
import LocalAuthentication

// MARK: - BiometricType

enum BiometricType {
    case faceID
    case touchID
    case none
}

// MARK: - BiometricError

enum BiometricError: Error, LocalizedError {
    case notAvailable
    case notEnrolled
    case cancelled
    case failed(String)
    case lockedOut

    var errorDescription: String? {
        switch self {
        case .notAvailable:  return "Biometric authentication is not available on this device."
        case .notEnrolled:   return "No biometrics are enrolled on this device."
        case .cancelled:     return "Biometric authentication was cancelled."
        case .failed(let r): return "Biometric authentication failed: \(r)"
        case .lockedOut:     return "Biometric authentication is locked out. Use device passcode."
        }
    }
}

// MARK: - BiometricService

final class BiometricService {
    static let shared = BiometricService()

    private var failureCount = 0
    private let maxFailures  = 3

    // MARK: - Available Biometric Type

    var availableBiometricType: BiometricType {
        let ctx = LAContext()
        var error: NSError?
        guard ctx.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics,
                                    error: &error) else { return .none }
        switch ctx.biometryType {
        case .faceID:   return .faceID
        case .touchID:  return .touchID
        default:        return .none
        }
    }

    // MARK: - Authentication

    /// Authenticates the user with biometrics.
    /// After `maxFailures` consecutive failures the policy automatically falls
    /// back to the device passcode (`.deviceOwnerAuthentication`).
    func authenticate(reason: String,
                      completion: @escaping (Result<Void, BiometricError>) -> Void) {
        let ctx = LAContext()
        ctx.localizedFallbackTitle = "Use Passcode"

        // Choose policy based on failure history.
        let policy: LAPolicy = failureCount >= maxFailures
            ? .deviceOwnerAuthentication
            : .deviceOwnerAuthenticationWithBiometrics

        var authError: NSError?
        guard ctx.canEvaluatePolicy(policy, error: &authError) else {
            let mapped = mapError(authError)
            completion(.failure(mapped))
            return
        }

        ctx.evaluatePolicy(policy, localizedReason: reason) { [weak self] success, error in
            DispatchQueue.main.async {
                guard let self = self else { return }
                if success {
                    self.failureCount = 0
                    completion(.success(()))
                } else {
                    self.failureCount += 1
                    completion(.failure(self.mapError(error as NSError?)))
                }
            }
        }
    }

    // MARK: - Availability Check

    func isBiometricAvailable() -> Bool {
        let ctx = LAContext()
        var error: NSError?
        return ctx.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics,
                                     error: &error)
    }

    // MARK: - Failure Count Reset

    func resetFailureCount() {
        failureCount = 0
    }

    // MARK: - Private

    private func mapError(_ error: NSError?) -> BiometricError {
        guard let error = error else { return .failed("Unknown error") }
        switch error.code {
        case LAError.authenticationFailed.rawValue:
            return .failed(error.localizedDescription)
        case LAError.userCancel.rawValue,
             LAError.appCancel.rawValue,
             LAError.systemCancel.rawValue:
            return .cancelled
        case LAError.biometryNotAvailable.rawValue,
             LAError.passcodeNotSet.rawValue:
            return .notAvailable
        case LAError.biometryNotEnrolled.rawValue:
            return .notEnrolled
        case LAError.biometryLockout.rawValue:
            return .lockedOut
        default:
            return .failed(error.localizedDescription)
        }
    }
}
