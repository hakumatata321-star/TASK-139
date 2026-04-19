import UIKit

// MARK: - ErrorBannerView

final class ErrorBannerView: UIView {

    // MARK: Severity

    enum Severity {
        case info
        case warning
        case error

        var backgroundColor: UIColor {
            switch self {
            case .info: return .systemBlue
            case .warning: return .systemOrange
            case .error: return .systemRed
            }
        }

        var iconName: String {
            switch self {
            case .info: return "info.circle.fill"
            case .warning: return "exclamationmark.triangle.fill"
            case .error: return "xmark.circle.fill"
            }
        }

        var accessibilityPrefix: String {
            switch self {
            case .info: return "Info"
            case .warning: return "Warning"
            case .error: return "Error"
            }
        }
    }

    // MARK: Subviews

    private let iconImageView: UIImageView = {
        let iv = UIImageView()
        iv.contentMode = .scaleAspectFit
        iv.tintColor = .white
        iv.translatesAutoresizingMaskIntoConstraints = false
        iv.widthAnchor.constraint(equalToConstant: 20).isActive = true
        iv.heightAnchor.constraint(equalToConstant: 20).isActive = true
        return iv
    }()

    private let messageLabel: UILabel = {
        let l = UILabel()
        l.font = .systemFont(ofSize: 14, weight: .medium)
        l.textColor = .white
        l.numberOfLines = 0
        l.translatesAutoresizingMaskIntoConstraints = false
        return l
    }()

    private let closeButton: UIButton = {
        let b = UIButton(type: .system)
        b.setImage(UIImage(systemName: "xmark"), for: .normal)
        b.tintColor = UIColor.white.withAlphaComponent(0.8)
        b.translatesAutoresizingMaskIntoConstraints = false
        b.widthAnchor.constraint(equalToConstant: 44).isActive = true
        b.heightAnchor.constraint(equalToConstant: 44).isActive = true
        return b
    }()

    private let contentStack: UIStackView = {
        let sv = UIStackView()
        sv.axis = .horizontal
        sv.alignment = .center
        sv.spacing = 10
        sv.translatesAutoresizingMaskIntoConstraints = false
        return sv
    }()

    // MARK: State

    private var dismissTimer: Timer?
    private var topConstraint: NSLayoutConstraint?
    private weak var hostView: UIView?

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
        layer.cornerRadius = 10
        layer.shadowColor = UIColor.black.cgColor
        layer.shadowOffset = CGSize(width: 0, height: 4)
        layer.shadowRadius = 8
        layer.shadowOpacity = 0.18
        clipsToBounds = false
        translatesAutoresizingMaskIntoConstraints = false

        contentStack.addArrangedSubview(iconImageView)
        contentStack.addArrangedSubview(messageLabel)
        contentStack.addArrangedSubview(closeButton)
        addSubview(contentStack)

        NSLayoutConstraint.activate([
            contentStack.topAnchor.constraint(equalTo: topAnchor, constant: 10),
            contentStack.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -10),
            contentStack.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 14),
            contentStack.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -6)
        ])

        closeButton.addTarget(self, action: #selector(closeTapped), for: .touchUpInside)

        // Swipe up to dismiss
        let swipe = UISwipeGestureRecognizer(target: self, action: #selector(swiped))
        swipe.direction = .up
        addGestureRecognizer(swipe)

        isAccessibilityElement = true
        accessibilityTraits = [.staticText, .button]
    }

    // MARK: Public API

    func show(message: String, severity: Severity, in view: UIView, duration: TimeInterval = 3.0) {
        // Remove any existing banner from this view
        view.subviews.compactMap { $0 as? ErrorBannerView }.forEach { $0.removeFromParent() }

        self.hostView = view
        configure(message: message, severity: severity)

        view.addSubview(self)

        let guide = view.safeAreaLayoutGuide
        let hiddenTop = self.topAnchor.constraint(equalTo: guide.topAnchor, constant: -200)
        hiddenTop.isActive = true
        topConstraint = hiddenTop

        NSLayoutConstraint.activate([
            leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 16),
            trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -16)
        ])

        view.layoutIfNeeded()

        // Animate slide down
        hiddenTop.constant = 16
        UIView.animate(withDuration: 0.4, delay: 0, usingSpringWithDamping: 0.75, initialSpringVelocity: 0.5, options: .curveEaseOut) {
            view.layoutIfNeeded()
        }

        accessibilityLabel = "\(severity.accessibilityPrefix): \(message)"
        UIAccessibility.post(notification: .announcement, argument: accessibilityLabel)

        // Auto-dismiss
        dismissTimer?.invalidate()
        if duration > 0 {
            dismissTimer = Timer.scheduledTimer(withTimeInterval: duration, repeats: false) { [weak self] _ in
                self?.hide()
            }
        }
    }

    func hide() {
        dismissTimer?.invalidate()
        dismissTimer = nil
        guard let superview = superview else { return }
        topConstraint?.constant = -200
        UIView.animate(withDuration: 0.3, animations: {
            superview.layoutIfNeeded()
        }, completion: { [weak self] _ in
            self?.removeFromSuperview()
        })
    }

    func updateMessage(_ message: String) {
        messageLabel.text = message
    }

    // MARK: Private

    private func configure(message: String, severity: Severity) {
        backgroundColor = severity.backgroundColor
        messageLabel.text = message

        let config = UIImage.SymbolConfiguration(pointSize: 16, weight: .medium)
        iconImageView.image = UIImage(systemName: severity.iconName, withConfiguration: config)
    }

    private func removeFromParent() {
        dismissTimer?.invalidate()
        removeFromSuperview()
    }

    @objc private func closeTapped() {
        hide()
    }

    @objc private func swiped() {
        hide()
    }
}
