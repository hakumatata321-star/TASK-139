import Foundation
import UIKit
import RxSwift

// MARK: - StepUpReason

enum StepUpReason: String {
    case creditLimitChange    = "Credit limit change"
    case returnApproval       = "Return/Refund approval"
    case courseUnpublish      = "Course unpublish"
    case supplierCreditChange = "Supplier credit change"
    case adminAction          = "Administrative action"
}

// MARK: - StepUpError

enum StepUpError: Error, LocalizedError {
    case cancelled
    case failed(String)
    case biometricUnavailable

    var errorDescription: String? {
        switch self {
        case .cancelled:
            return "Step-up authentication was cancelled."
        case .failed(let reason):
            return "Step-up authentication failed: \(reason)"
        case .biometricUnavailable:
            return "Biometric authentication is unavailable; please enter your password."
        }
    }
}

// MARK: - StepUpValidator

final class StepUpValidator {

    static let shared = StepUpValidator()

    private let validationWindow: TimeInterval = 120   // 2 minutes
    private var lastValidation: Date?
    private var validationToken: String?

    private init() {}

    // MARK: - Validation State

    /// `true` when a valid step-up token exists and the 2-minute window has not expired.
    var isCurrentlyValidated: Bool {
        guard validationToken != nil, let last = lastValidation else { return false }
        return Date().timeIntervalSince(last) < validationWindow
    }

    // MARK: - Validate

    /// Performs step-up validation via biometric (preferred) or falls back to a
    /// password prompt presented over `presentingViewController`.
    ///
    /// Returns an `Observable<Bool>` that emits `true` once validated and
    /// completes, or emits an error if the user cancels / fails.
    func validate(reason: StepUpReason,
                  presentingViewController: UIViewController) -> Observable<Bool> {

        // Reuse existing valid token.
        if isCurrentlyValidated {
            return Observable.just(true)
        }

        return Observable.create { [weak self] observer in
            guard let self = self else {
                observer.onCompleted()
                return Disposables.create()
            }

            let biometric = BiometricService.shared

            if biometric.isBiometricAvailable() {
                // Attempt biometric step-up.
                biometric.authenticate(reason: reason.rawValue) { result in
                    switch result {
                    case .success:
                        self.recordValidation()
                        observer.onNext(true)
                        observer.onCompleted()
                    case .failure(let bioError):
                        switch bioError {
                        case .cancelled:
                            observer.onError(StepUpError.cancelled)
                        case .lockedOut, .notAvailable, .notEnrolled:
                            // Fall through to password prompt.
                            self.presentPasswordPrompt(
                                reason: reason,
                                over: presentingViewController,
                                observer: observer
                            )
                        case .failed(let msg):
                            observer.onError(StepUpError.failed(msg))
                        }
                    }
                }
            } else {
                // No biometric – show password prompt directly.
                self.presentPasswordPrompt(
                    reason: reason,
                    over: presentingViewController,
                    observer: observer
                )
            }

            return Disposables.create()
        }
    }

    // MARK: - Invalidate

    /// Clears the cached step-up token immediately.
    func invalidate() {
        validationToken = nil
        lastValidation  = nil
        try? KeychainService.shared.delete(.stepUpToken)
    }

    // MARK: - Private

    private func recordValidation() {
        let token = generateToken()
        validationToken = token
        lastValidation  = Date()
        try? KeychainService.shared.setString(token, for: .stepUpToken)
    }

    private func generateToken() -> String {
        var bytes = [UInt8](repeating: 0, count: 16)
        _ = SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes)
        return Data(bytes).base64EncodedString()
    }

    /// Presents an alert-based password prompt. In production this would be a
    /// dedicated secure view controller; here we use `UIAlertController` for
    /// completeness while keeping the code self-contained.
    private func presentPasswordPrompt(reason: StepUpReason,
                                       over viewController: UIViewController,
                                       observer: AnyObserver<Bool>) {

        DispatchQueue.main.async {
            let alert = UIAlertController(
                title: "Confirm Identity",
                message: "Re-enter your password to proceed with: \(reason.rawValue)",
                preferredStyle: .alert
            )

            alert.addTextField { tf in
                tf.placeholder     = "Password"
                tf.isSecureTextEntry = true
            }

            let confirm = UIAlertAction(title: "Confirm", style: .default) { [weak self] _ in
                guard let self = self else { return }
                let entered = alert.textFields?.first?.text ?? ""
                let authService = AuthService.shared
                guard let user = authService.currentUser else {
                    observer.onError(StepUpError.failed("No active session."))
                    return
                }
                if HashingService.shared.verifyPassword(entered, hash: user.passwordHash) {
                    self.recordValidation()
                    observer.onNext(true)
                    observer.onCompleted()
                } else {
                    observer.onError(StepUpError.failed("Incorrect password."))
                }
            }

            let cancel = UIAlertAction(title: "Cancel", style: .cancel) { _ in
                observer.onError(StepUpError.cancelled)
            }

            alert.addAction(confirm)
            alert.addAction(cancel)
            viewController.present(alert, animated: true)
        }
    }
}
