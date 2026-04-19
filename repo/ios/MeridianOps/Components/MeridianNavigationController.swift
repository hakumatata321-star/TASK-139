import UIKit

// MARK: - MeridianNavigationController

final class MeridianNavigationController: UINavigationController {

    // MARK: Brand constants

    private enum Brand {
        static let primaryBlue = UIColor(red: 0.11, green: 0.42, blue: 0.87, alpha: 1.0)
        static let titleFont = UIFont.systemFont(ofSize: 17, weight: .semibold)
        static let largeTitleFont = UIFont.systemFont(ofSize: 34, weight: .bold)
    }

    // MARK: Lifecycle

    override func viewDidLoad() {
        super.viewDidLoad()
        configureAppearance()
        configureDelegate()
    }

    // MARK: Init overrides

    override init(rootViewController: UIViewController) {
        super.init(rootViewController: rootViewController)
    }

    override init(navigationBarClass: AnyClass?, toolbarClass: AnyClass?) {
        super.init(navigationBarClass: navigationBarClass, toolbarClass: toolbarClass)
    }

    override init(nibName nibNameOrNil: String?, bundle nibBundleOrNil: Bundle?) {
        super.init(nibName: nibNameOrNil, bundle: nibBundleOrNil)
    }

    required init?(coder aDecoder: NSCoder) {
        super.init(coder: aDecoder)
    }

    // MARK: Appearance Configuration

    private func configureAppearance() {
        // MARK: Tint
        navigationBar.tintColor = Brand.primaryBlue

        // MARK: Large titles
        navigationBar.prefersLargeTitles = true

        // MARK: Build appearance objects
        let standardAppearance = buildStandardAppearance()
        let scrollEdgeAppearance = buildScrollEdgeAppearance()
        let compactAppearance = buildCompactAppearance()

        navigationBar.standardAppearance = standardAppearance
        navigationBar.scrollEdgeAppearance = scrollEdgeAppearance
        navigationBar.compactAppearance = compactAppearance
        navigationBar.compactScrollEdgeAppearance = compactAppearance

        // Ensure opaque regardless of scroll position
        navigationBar.isTranslucent = false
    }

    private func buildStandardAppearance() -> UINavigationBarAppearance {
        let appearance = UINavigationBarAppearance()
        appearance.configureWithOpaqueBackground()
        appearance.backgroundColor = .systemBackground
        appearance.shadowColor = .separator

        // Standard title
        appearance.titleTextAttributes = [
            .font: Brand.titleFont,
            .foregroundColor: UIColor.label
        ]

        // Large title
        appearance.largeTitleTextAttributes = [
            .font: Brand.largeTitleFont,
            .foregroundColor: UIColor.label
        ]

        // Back button
        configureBackButton(in: appearance)

        return appearance
    }

    private func buildScrollEdgeAppearance() -> UINavigationBarAppearance {
        let appearance = UINavigationBarAppearance()
        appearance.configureWithOpaqueBackground()
        appearance.backgroundColor = .systemBackground
        // No shadow at scroll edge (seamless with content)
        appearance.shadowColor = .clear

        appearance.titleTextAttributes = [
            .font: Brand.titleFont,
            .foregroundColor: UIColor.label
        ]
        appearance.largeTitleTextAttributes = [
            .font: Brand.largeTitleFont,
            .foregroundColor: UIColor.label
        ]

        configureBackButton(in: appearance)
        return appearance
    }

    private func buildCompactAppearance() -> UINavigationBarAppearance {
        let appearance = UINavigationBarAppearance()
        appearance.configureWithOpaqueBackground()
        appearance.backgroundColor = .systemBackground
        appearance.shadowColor = .separator

        let compactTitleFont = UIFont.systemFont(ofSize: 15, weight: .semibold)
        appearance.titleTextAttributes = [
            .font: compactTitleFont,
            .foregroundColor: UIColor.label
        ]

        configureBackButton(in: appearance)
        return appearance
    }

    private func configureBackButton(in appearance: UINavigationBarAppearance) {
        let backImage = UIImage(systemName: "chevron.left")?
            .withTintColor(Brand.primaryBlue, renderingMode: .alwaysOriginal)

        let backButtonAppearance = UIBarButtonItemAppearance()
        backButtonAppearance.normal.titleTextAttributes = [
            .foregroundColor: Brand.primaryBlue,
            .font: UIFont.systemFont(ofSize: 16, weight: .regular)
        ]

        appearance.backButtonAppearance = backButtonAppearance
        appearance.setBackIndicatorImage(backImage, transitionMaskImage: backImage)
    }

    // MARK: Delegate

    private func configureDelegate() {
        delegate = self
    }

    // MARK: Status Bar

    override var preferredStatusBarStyle: UIStatusBarStyle {
        return topViewController?.preferredStatusBarStyle ?? .default
    }

    override var childForStatusBarStyle: UIViewController? {
        return topViewController
    }

    // MARK: Rotation support

    override var shouldAutorotate: Bool {
        return topViewController?.shouldAutorotate ?? true
    }

    override var supportedInterfaceOrientations: UIInterfaceOrientationMask {
        return topViewController?.supportedInterfaceOrientations ?? .portrait
    }
}

// MARK: - UINavigationControllerDelegate

extension MeridianNavigationController: UINavigationControllerDelegate {

    func navigationController(
        _ navigationController: UINavigationController,
        willShow viewController: UIViewController,
        animated: Bool
    ) {
        // Enforce large title display mode based on position in stack
        if navigationController.viewControllers.first === viewController {
            viewController.navigationItem.largeTitleDisplayMode = .always
        } else {
            // Nested VCs use automatic (respects their own setting)
            if viewController.navigationItem.largeTitleDisplayMode == .automatic {
                viewController.navigationItem.largeTitleDisplayMode = .never
            }
        }
    }

    func navigationController(
        _ navigationController: UINavigationController,
        didShow viewController: UIViewController,
        animated: Bool
    ) {
        // Update interactivePopGestureRecognizer
        interactivePopGestureRecognizer?.isEnabled = viewControllers.count > 1
    }
}

// MARK: - UIViewController extension for navigation helpers

extension UIViewController {

    /// Sets a standardised right-side loading indicator in the navigation bar.
    func setNavigationBarLoading(_ loading: Bool) {
        if loading {
            let spinner = UIActivityIndicatorView(style: .medium)
            spinner.startAnimating()
            navigationItem.rightBarButtonItem = UIBarButtonItem(customView: spinner)
        }
        // Caller should restore the original right bar button on completion
    }
}
