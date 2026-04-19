import UIKit

// MARK: - LoadingOverlayView

final class LoadingOverlayView: UIView {

    // MARK: Subviews

    private let activityIndicator: UIActivityIndicatorView = {
        let ai = UIActivityIndicatorView(style: .large)
        ai.color = .white
        ai.translatesAutoresizingMaskIntoConstraints = false
        return ai
    }()

    private let messageLabel: UILabel = {
        let l = UILabel()
        l.font = .systemFont(ofSize: 14, weight: .medium)
        l.textColor = .white
        l.textAlignment = .center
        l.numberOfLines = 0
        l.adjustsFontForContentSizeCategory = true
        l.translatesAutoresizingMaskIntoConstraints = false
        return l
    }()

    private let containerView: UIView = {
        let v = UIView()
        v.backgroundColor = UIColor(white: 0.1, alpha: 0.9)
        v.layer.cornerRadius = 16
        v.layer.shadowColor = UIColor.black.cgColor
        v.layer.shadowOffset = CGSize(width: 0, height: 4)
        v.layer.shadowRadius = 12
        v.layer.shadowOpacity = 0.3
        v.clipsToBounds = false
        v.translatesAutoresizingMaskIntoConstraints = false
        return v
    }()

    private let contentStack: UIStackView = {
        let sv = UIStackView()
        sv.axis = .vertical
        sv.alignment = .center
        sv.spacing = 14
        sv.translatesAutoresizingMaskIntoConstraints = false
        return sv
    }()

    // MARK: Init

    override init(frame: CGRect) {
        super.init(frame: frame)
        commonInit()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        commonInit()
    }

    private func commonInit() {
        translatesAutoresizingMaskIntoConstraints = false
        backgroundColor = UIColor.black.withAlphaComponent(0.45)
        isUserInteractionEnabled = true   // blocks touches beneath
        alpha = 0

        contentStack.addArrangedSubview(activityIndicator)
        contentStack.addArrangedSubview(messageLabel)

        containerView.addSubview(contentStack)
        addSubview(containerView)

        NSLayoutConstraint.activate([
            // Container: centered, min size
            containerView.centerXAnchor.constraint(equalTo: centerXAnchor),
            containerView.centerYAnchor.constraint(equalTo: centerYAnchor),
            containerView.widthAnchor.constraint(greaterThanOrEqualToConstant: 140),

            // Content stack inside container
            contentStack.topAnchor.constraint(equalTo: containerView.topAnchor, constant: 24),
            contentStack.bottomAnchor.constraint(equalTo: containerView.bottomAnchor, constant: -24),
            contentStack.leadingAnchor.constraint(equalTo: containerView.leadingAnchor, constant: 24),
            contentStack.trailingAnchor.constraint(equalTo: containerView.trailingAnchor, constant: -24)
        ])

        // Accessibility
        isAccessibilityElement = false
        activityIndicator.isAccessibilityElement = false
        messageLabel.isAccessibilityElement = true
        accessibilityViewIsModal = true
    }

    // MARK: Public API

    func show(message: String, in view: UIView) {
        // Remove any existing overlay from view
        view.subviews.compactMap { $0 as? LoadingOverlayView }.forEach { $0.hide() }

        messageLabel.text = message
        messageLabel.isHidden = message.isEmpty

        view.addSubview(self)
        NSLayoutConstraint.activate([
            topAnchor.constraint(equalTo: view.topAnchor),
            bottomAnchor.constraint(equalTo: view.bottomAnchor),
            leadingAnchor.constraint(equalTo: view.leadingAnchor),
            trailingAnchor.constraint(equalTo: view.trailingAnchor)
        ])

        activityIndicator.startAnimating()
        UIView.animate(withDuration: 0.25, delay: 0, options: .curveEaseOut) {
            self.alpha = 1
        }

        UIAccessibility.post(notification: .screenChanged, argument: messageLabel)
    }

    func hide() {
        UIView.animate(withDuration: 0.2, delay: 0, options: .curveEaseIn, animations: {
            self.alpha = 0
        }, completion: { [weak self] _ in
            self?.activityIndicator.stopAnimating()
            self?.removeFromSuperview()
        })
    }

    func updateMessage(_ message: String) {
        UIView.transition(with: messageLabel, duration: 0.2, options: .transitionCrossDissolve) {
            self.messageLabel.text = message
            self.messageLabel.isHidden = message.isEmpty
        }
        UIAccessibility.post(notification: .announcement, argument: message)
    }
}

// MARK: - UIViewController Extension

extension UIViewController {

    private static var overlayKey: UInt8 = 0

    /// Shared overlay reference stored on the view controller.
    private var loadingOverlay: LoadingOverlayView? {
        get { objc_getAssociatedObject(self, &UIViewController.overlayKey) as? LoadingOverlayView }
        set { objc_setAssociatedObject(self, &UIViewController.overlayKey, newValue, .OBJC_ASSOCIATION_RETAIN_NONATOMIC) }
    }

    func showLoading(message: String = "Loading…") {
        if loadingOverlay == nil {
            loadingOverlay = LoadingOverlayView()
        }
        loadingOverlay?.show(message: message, in: view)
    }

    func hideLoading() {
        loadingOverlay?.hide()
        loadingOverlay = nil
    }

    func updateLoadingMessage(_ message: String) {
        loadingOverlay?.updateMessage(message)
    }
}
