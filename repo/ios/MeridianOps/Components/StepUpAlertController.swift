import UIKit
import LocalAuthentication

// MARK: - StepUpAlertController

final class StepUpAlertController: UIAlertController {

    // MARK: Constants

    private static let countdownSeconds = 120 // 2-minute window

    // MARK: Callbacks

    var onValidated: (() -> Void)?
    var onCancelled: (() -> Void)?

    // MARK: Private state

    private var countdown: Int = StepUpAlertController.countdownSeconds
    private var countdownTimer: Timer?
    private var reason: String = ""
    private var passwordAction: UIAlertAction?
    private var isBiometricPhase: Bool = true

    // MARK: Static factory

    @discardableResult
    static func present(
        reason: String,
        in viewController: UIViewController,
        onValidated: @escaping () -> Void,
        onCancelled: @escaping () -> Void
    ) -> StepUpAlertController {
        let controller = StepUpAlertController()
        controller.reason = reason
        controller.onValidated = onValidated
        controller.onCancelled = onCancelled

        // Try biometric first
        let context = LAContext()
        var biometricError: NSError?
        let canUseBiometrics = context.canEvaluatePolicy(
            .deviceOwnerAuthenticationWithBiometrics,
            error: &biometricError)

        if canUseBiometrics {
            controller.attemptBiometric(reason: reason, in: viewController)
        } else {
            controller.presentPasswordFallback(in: viewController)
        }

        return controller
    }

    // MARK: Biometric

    private func attemptBiometric(reason: String, in viewController: UIViewController) {
        let context = LAContext()
        context.localizedCancelTitle = "Use Password"
        context.evaluatePolicy(
            .deviceOwnerAuthenticationWithBiometrics,
            localizedReason: reason
        ) { [weak self] success, error in
            DispatchQueue.main.async {
                guard let self = self else { return }
                if success {
                    self.onValidated?()
                } else {
                    // Biometric failed or cancelled — fall back to password
                    self.presentPasswordFallback(in: viewController)
                }
            }
        }
    }

    // MARK: Password Fallback

    private func presentPasswordFallback(in viewController: UIViewController) {
        isBiometricPhase = false
        countdown = StepUpAlertController.countdownSeconds

        let alert = buildPasswordAlert()
        viewController.present(alert, animated: true)
        startCountdown(for: alert)
    }

    private func buildPasswordAlert() -> UIAlertController {
        let alert = UIAlertController(
            title: "Re-authenticate",
            message: buildCountdownMessage(),
            preferredStyle: .alert
        )

        alert.addTextField { tf in
            tf.placeholder = "Password"
            tf.isSecureTextEntry = true
            tf.returnKeyType = .done
            tf.autocorrectionType = .no
            tf.autocapitalizationType = .none
        }

        let confirmAction = UIAlertAction(title: "Confirm", style: .default) { [weak self, weak alert] _ in
            guard let self = self else { return }
            self.countdownTimer?.invalidate()
            let password = alert?.textFields?.first?.text ?? ""
            self.validatePassword(password, in: alert)
        }
        confirmAction.isEnabled = false
        passwordAction = confirmAction
        alert.addAction(confirmAction)

        let cancelAction = UIAlertAction(title: "Cancel", style: .cancel) { [weak self] _ in
            self?.countdownTimer?.invalidate()
            self?.onCancelled?()
        }
        alert.addAction(cancelAction)

        // Enable confirm when text is entered
        NotificationCenter.default.addObserver(
            forName: UITextField.textDidChangeNotification,
            object: alert.textFields?.first,
            queue: .main
        ) { [weak self] notification in
            if let tf = notification.object as? UITextField {
                self?.passwordAction?.isEnabled = !(tf.text?.isEmpty ?? true)
            }
        }

        return alert
    }

    private func buildCountdownMessage() -> String {
        let minutes = countdown / 60
        let seconds = countdown % 60
        return "Enter your password to confirm this action.\n\nSession expires in \(String(format: "%d:%02d", minutes, seconds))"
    }

    // MARK: Countdown Timer

    private func startCountdown(for alert: UIAlertController) {
        countdownTimer?.invalidate()
        countdownTimer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self, weak alert] timer in
            guard let self = self, let alert = alert else {
                timer.invalidate()
                return
            }
            self.countdown -= 1
            alert.message = self.buildCountdownMessage()

            if self.countdown <= 0 {
                timer.invalidate()
                alert.dismiss(animated: true) {
                    self.onCancelled?()
                }
            }
        }
    }

    // MARK: Password Validation

    private func validatePassword(_ password: String, in alert: UIAlertController?) {
        // Delegate actual validation to the caller via the onValidated callback.
        // In production this would call AuthService.shared.verifyPassword(password).
        // Here we verify using LAContext which triggers device credential check.
        let context = LAContext()
        context.evaluatePolicy(
            .deviceOwnerAuthentication,
            localizedReason: reason
        ) { [weak self] success, error in
            DispatchQueue.main.async {
                guard let self = self else { return }
                if success {
                    self.onValidated?()
                } else {
                    self.showValidationError(in: alert)
                }
            }
        }
    }

    private func showValidationError(in alert: UIAlertController?) {
        guard let alert = alert else { return }
        let originalMessage = alert.message
        alert.message = "Incorrect password. Please try again.\n\nSession expires in \(buildRemainingTime())"
        alert.textFields?.first?.text = ""
        passwordAction?.isEnabled = false

        // Shake the text field
        if let tf = alert.textFields?.first {
            shakeView(tf)
        }

        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { [weak self] in
            alert.message = self?.buildCountdownMessage() ?? originalMessage
        }
    }

    private func buildRemainingTime() -> String {
        let minutes = countdown / 60
        let seconds = countdown % 60
        return String(format: "%d:%02d", minutes, seconds)
    }

    private func shakeView(_ view: UIView) {
        let animation = CAKeyframeAnimation(keyPath: "transform.translation.x")
        animation.timingFunction = CAMediaTimingFunction(name: .linear)
        animation.duration = 0.4
        animation.values = [-10, 10, -8, 8, -5, 5, 0]
        view.layer.add(animation, forKey: "shake")
    }

    // MARK: Cleanup

    deinit {
        countdownTimer?.invalidate()
        NotificationCenter.default.removeObserver(self)
    }
}

// MARK: - UIViewController Extension for convenience

extension UIViewController {

    /// Present a step-up authentication prompt before executing a sensitive action.
    func requireStepUp(
        reason: String,
        onValidated: @escaping () -> Void,
        onCancelled: (() -> Void)? = nil
    ) {
        StepUpAlertController.present(
            reason: reason,
            in: self,
            onValidated: onValidated,
            onCancelled: onCancelled ?? {}
        )
    }
}
