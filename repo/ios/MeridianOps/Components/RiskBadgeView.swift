import UIKit

// MARK: - RiskBadgeView

final class RiskBadgeView: UIView {

    // MARK: Level

    enum Level {
        case low
        case medium
        case high

        var color: UIColor {
            switch self {
            case .low: return .systemGreen
            case .medium: return .systemOrange
            case .high: return .systemRed
            }
        }

        var text: String {
            switch self {
            case .low: return "Low"
            case .medium: return "Medium"
            case .high: return "High"
            }
        }

        var accessibilityLabel: String {
            switch self {
            case .low: return "Low Risk"
            case .medium: return "Medium Risk"
            case .high: return "High Risk"
            }
        }
    }

    // MARK: Public property

    var level: Level = .low {
        didSet {
            guard oldValue != level else { return }
            update()
        }
    }

    // MARK: Private subviews

    private let label: UILabel = {
        let l = UILabel()
        l.font = .systemFont(ofSize: 11, weight: .semibold)
        l.textAlignment = .center
        l.adjustsFontForContentSizeCategory = true
        l.translatesAutoresizingMaskIntoConstraints = false
        return l
    }()

    private let iconImageView: UIImageView = {
        let iv = UIImageView()
        iv.contentMode = .scaleAspectFit
        iv.translatesAutoresizingMaskIntoConstraints = false
        iv.widthAnchor.constraint(equalToConstant: 10).isActive = true
        iv.heightAnchor.constraint(equalToConstant: 10).isActive = true
        return iv
    }()

    private let stackView: UIStackView = {
        let sv = UIStackView()
        sv.axis = .horizontal
        sv.alignment = .center
        sv.spacing = 4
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
        layer.cornerRadius = 10
        layer.borderWidth = 1.0
        clipsToBounds = true

        stackView.addArrangedSubview(iconImageView)
        stackView.addArrangedSubview(label)
        addSubview(stackView)

        NSLayoutConstraint.activate([
            stackView.topAnchor.constraint(equalTo: topAnchor, constant: 3),
            stackView.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -3),
            stackView.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 8),
            stackView.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -8),
            heightAnchor.constraint(greaterThanOrEqualToConstant: 22)
        ])

        update()
        isAccessibilityElement = true
        accessibilityTraits = .staticText
    }

    // MARK: Update

    private func update() {
        backgroundColor = level.color.withAlphaComponent(0.12)
        layer.borderColor = level.color.withAlphaComponent(0.5).cgColor
        label.text = level.text
        label.textColor = level.color

        let iconName: String
        switch level {
        case .low: iconName = "checkmark.circle.fill"
        case .medium: iconName = "exclamationmark.triangle.fill"
        case .high: iconName = "xmark.octagon.fill"
        }
        let iconConfig = UIImage.SymbolConfiguration(pointSize: 10, weight: .medium)
        iconImageView.image = UIImage(systemName: iconName, withConfiguration: iconConfig)
        iconImageView.tintColor = level.color

        accessibilityLabel = level.accessibilityLabel
    }

    // MARK: Layout

    override var intrinsicContentSize: CGSize {
        let labelSize = label.intrinsicContentSize
        // icon (10) + spacing (4) + label width + horizontal padding (16) + vertical padding (6)
        return CGSize(width: 10 + 4 + labelSize.width + 16, height: 22)
    }
}

// MARK: - Equatable conformance for Level

extension RiskBadgeView.Level: Equatable {}
