import UIKit

// MARK: - EmptyStateView

final class EmptyStateView: UIView {

    // MARK: Public properties

    var image: UIImage? {
        didSet { updateContent() }
    }

    var title: String = "" {
        didSet { updateContent() }
    }

    var message: String = "" {
        didSet { updateContent() }
    }

    var actionTitle: String? {
        didSet { updateContent() }
    }

    var action: (() -> Void)?

    // MARK: Private subviews

    private let imageView: UIImageView = {
        let iv = UIImageView()
        iv.contentMode = .scaleAspectFit
        iv.tintColor = .tertiaryLabel
        iv.translatesAutoresizingMaskIntoConstraints = false
        return iv
    }()

    private let titleLabel: UILabel = {
        let l = UILabel()
        l.font = .systemFont(ofSize: 20, weight: .semibold)
        l.textColor = .label
        l.textAlignment = .center
        l.numberOfLines = 0
        l.adjustsFontForContentSizeCategory = true
        l.translatesAutoresizingMaskIntoConstraints = false
        return l
    }()

    private let messageLabel: UILabel = {
        let l = UILabel()
        l.font = .systemFont(ofSize: 15)
        l.textColor = .secondaryLabel
        l.textAlignment = .center
        l.numberOfLines = 0
        l.adjustsFontForContentSizeCategory = true
        l.translatesAutoresizingMaskIntoConstraints = false
        return l
    }()

    private lazy var actionButton: UIButton = {
        var config = UIButton.Configuration.filled()
        config.cornerStyle = .capsule
        config.contentInsets = NSDirectionalEdgeInsets(top: 10, leading: 24, bottom: 10, trailing: 24)
        let b = UIButton(configuration: config)
        b.translatesAutoresizingMaskIntoConstraints = false
        b.addTarget(self, action: #selector(actionButtonTapped), for: .touchUpInside)
        b.isHidden = true
        return b
    }()

    private let stackView: UIStackView = {
        let sv = UIStackView()
        sv.axis = .vertical
        sv.alignment = .center
        sv.spacing = 12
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
        stackView.addArrangedSubview(imageView)
        stackView.addArrangedSubview(titleLabel)
        stackView.addArrangedSubview(messageLabel)
        stackView.addArrangedSubview(actionButton)
        stackView.setCustomSpacing(20, after: imageView)
        stackView.setCustomSpacing(8, after: titleLabel)
        stackView.setCustomSpacing(20, after: messageLabel)

        addSubview(stackView)

        NSLayoutConstraint.activate([
            imageView.widthAnchor.constraint(equalToConstant: 80),
            imageView.heightAnchor.constraint(equalToConstant: 80),

            actionButton.heightAnchor.constraint(greaterThanOrEqualToConstant: 44),

            stackView.centerXAnchor.constraint(equalTo: centerXAnchor),
            stackView.centerYAnchor.constraint(equalTo: centerYAnchor),
            stackView.leadingAnchor.constraint(greaterThanOrEqualTo: leadingAnchor, constant: 24),
            stackView.trailingAnchor.constraint(lessThanOrEqualTo: trailingAnchor, constant: -24),
            stackView.topAnchor.constraint(greaterThanOrEqualTo: topAnchor, constant: 24),
            stackView.bottomAnchor.constraint(lessThanOrEqualTo: bottomAnchor, constant: -24)
        ])

        isAccessibilityElement = false
        titleLabel.isAccessibilityElement = true
        messageLabel.isAccessibilityElement = true
    }

    // MARK: Update

    private func updateContent() {
        if let image = image {
            let symbolConfig = UIImage.SymbolConfiguration(pointSize: 52, weight: .ultraLight)
            imageView.image = image.withConfiguration(symbolConfig)
            imageView.isHidden = false
        } else {
            imageView.isHidden = true
        }

        titleLabel.text = title
        titleLabel.isHidden = title.isEmpty

        messageLabel.text = message
        messageLabel.isHidden = message.isEmpty

        if let actionTitle = actionTitle, !actionTitle.isEmpty {
            var config = actionButton.configuration ?? UIButton.Configuration.filled()
            config.title = actionTitle
            actionButton.configuration = config
            actionButton.isHidden = false
        } else {
            actionButton.isHidden = true
        }
    }

    // MARK: Action

    @objc private func actionButtonTapped() {
        action?()
    }

    // MARK: Convenience factory

    static func make(
        image: UIImage?,
        title: String,
        message: String,
        actionTitle: String? = nil,
        action: (() -> Void)? = nil
    ) -> EmptyStateView {
        let v = EmptyStateView()
        v.image = image
        v.title = title
        v.message = message
        v.actionTitle = actionTitle
        v.action = action
        return v
    }
}
