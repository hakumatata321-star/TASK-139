import UIKit
import RxSwift
import RxCocoa

final class SplashViewController: UIViewController {

    // MARK: - Coordinator Callback

    var onFinish: (() -> Void)?

    // MARK: - UI Elements

    private let logoImageView: UIImageView = {
        let config = UIImage.SymbolConfiguration(pointSize: 80, weight: .regular, scale: .large)
        let image  = UIImage(systemName: "building.2.crop.circle.fill", withConfiguration: config)
        let iv     = UIImageView(image: image)
        iv.translatesAutoresizingMaskIntoConstraints = false
        iv.tintColor          = UIColor(named: "AccentColor") ?? .systemBlue
        iv.contentMode        = .scaleAspectFit
        iv.accessibilityLabel = "MeridianOps logo"
        return iv
    }()

    private let appNameLabel: UILabel = {
        let lbl = UILabel()
        lbl.translatesAutoresizingMaskIntoConstraints = false
        lbl.text                                       = "MeridianOps"
        lbl.font                                       = UIFont.systemFont(ofSize: 34, weight: .bold)
        lbl.adjustsFontForContentSizeCategory          = true
        lbl.textColor                                  = .label
        lbl.textAlignment                              = .center
        lbl.accessibilityTraits                        = .header
        return lbl
    }()

    private let taglineLabel: UILabel = {
        let lbl = UILabel()
        lbl.translatesAutoresizingMaskIntoConstraints = false
        lbl.text                                       = "Workforce Operations Platform"
        lbl.font                                       = UIFont.preferredFont(forTextStyle: .subheadline)
        lbl.adjustsFontForContentSizeCategory          = true
        lbl.textColor                                  = .secondaryLabel
        lbl.textAlignment                              = .center
        return lbl
    }()

    private let activityIndicator: UIActivityIndicatorView = {
        let ai = UIActivityIndicatorView(style: .medium)
        ai.translatesAutoresizingMaskIntoConstraints = false
        ai.hidesWhenStopped = true
        ai.startAnimating()
        return ai
    }()

    private let centerStack: UIStackView = {
        let sv = UIStackView()
        sv.translatesAutoresizingMaskIntoConstraints = false
        sv.axis      = .vertical
        sv.alignment = .center
        sv.spacing   = 12
        return sv
    }()

    // MARK: - Lifecycle

    override func loadView() {
        super.loadView()
        view.backgroundColor = .systemBackground
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        navigationController?.setNavigationBarHidden(true, animated: false)
        setupUI()
        setupConstraints()
        scheduleFinish()
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        navigationController?.setNavigationBarHidden(true, animated: animated)
    }

    // MARK: - Setup

    private func setupUI() {
        centerStack.addArrangedSubview(logoImageView)
        centerStack.addArrangedSubview(appNameLabel)
        centerStack.addArrangedSubview(taglineLabel)
        centerStack.addArrangedSubview(activityIndicator)
        centerStack.setCustomSpacing(4, after: appNameLabel)
        centerStack.setCustomSpacing(24, after: taglineLabel)

        view.addSubview(centerStack)
    }

    private func setupConstraints() {
        NSLayoutConstraint.activate([
            logoImageView.widthAnchor.constraint(equalToConstant: 100),
            logoImageView.heightAnchor.constraint(equalToConstant: 100),

            centerStack.centerXAnchor.constraint(equalTo: view.safeAreaLayoutGuide.centerXAnchor),
            centerStack.centerYAnchor.constraint(equalTo: view.safeAreaLayoutGuide.centerYAnchor),
            centerStack.leadingAnchor.constraint(greaterThanOrEqualTo: view.safeAreaLayoutGuide.leadingAnchor, constant: 32),
            centerStack.trailingAnchor.constraint(lessThanOrEqualTo: view.safeAreaLayoutGuide.trailingAnchor, constant: -32)
        ])
    }

    // MARK: - Timing

    private func scheduleFinish() {
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) { [weak self] in
            self?.activityIndicator.stopAnimating()
            self?.onFinish?()
        }
    }
}
