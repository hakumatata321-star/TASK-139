import UIKit
import RxSwift

class AppCoordinator {

    // MARK: - Properties
    let window: UIWindow
    var childCoordinators: [AnyObject] = []

    private let authService = AuthService.shared
    private let disposeBag = DisposeBag()

    // MARK: - Init

    init(window: UIWindow) {
        self.window = window
    }

    // MARK: - Start

    func start() {
        if authService.isLoggedIn {
            showMainApp()
        } else {
            showAuth()
        }

        // Listen for session expiry events to return to Auth
        authService.sessionExpired
            .observe(on: MainScheduler.instance)
            .subscribe(onNext: { [weak self] in
                self?.showAuth()
            })
            .disposed(by: disposeBag)
    }

    // MARK: - Auth Flow

    func showAuth() {
        // Remove any existing main app coordinators
        childCoordinators.removeAll()

        let navController = UINavigationController()
        navController.navigationBar.prefersLargeTitles = false

        let authCoordinator = AuthCoordinator(navigationController: navController)
        authCoordinator.parentCoordinator = self
        childCoordinators.append(authCoordinator)
        authCoordinator.start()

        window.rootViewController = navController
        window.makeKeyAndVisible()

        UIView.transition(
            with: window,
            duration: 0.35,
            options: .transitionCrossDissolve,
            animations: nil
        )
    }

    // MARK: - Main App Flow

    func showMainApp() {
        // Remove any existing auth coordinators
        childCoordinators.removeAll()

        let tabBarController = UITabBarController()

        // Training tab
        let trainingNav = UINavigationController()
        trainingNav.tabBarItem = UITabBarItem(
            title: "Training",
            image: UIImage(systemName: "book.fill"),
            selectedImage: UIImage(systemName: "book.fill")
        )
        let trainingCoordinator = TrainingCoordinator(navigationController: trainingNav)
        childCoordinators.append(trainingCoordinator)
        trainingCoordinator.start()

        // Clock-In tab
        let clockInNav = UINavigationController()
        clockInNav.tabBarItem = UITabBarItem(
            title: "Clock In",
            image: UIImage(systemName: "clock.fill"),
            selectedImage: UIImage(systemName: "clock.fill")
        )
        let clockInCoordinator = ClockInCoordinator(navigationController: clockInNav)
        childCoordinators.append(clockInCoordinator)
        clockInCoordinator.start()

        // Procurement tab
        let procurementNav = UINavigationController()
        procurementNav.tabBarItem = UITabBarItem(
            title: "Procurement",
            image: UIImage(systemName: "cart.fill"),
            selectedImage: UIImage(systemName: "cart.fill")
        )
        let procurementCoordinator = ProcurementCoordinator(navigationController: procurementNav)
        childCoordinators.append(procurementCoordinator)
        procurementCoordinator.start()

        // Analytics tab
        let analyticsNav = UINavigationController()
        analyticsNav.tabBarItem = UITabBarItem(
            title: "Analytics",
            image: UIImage(systemName: "chart.bar.fill"),
            selectedImage: UIImage(systemName: "chart.bar.fill")
        )
        let analyticsCoordinator = AnalyticsCoordinator(navigationController: analyticsNav)
        childCoordinators.append(analyticsCoordinator)
        analyticsCoordinator.start()

        tabBarController.viewControllers = [
            trainingNav,
            clockInNav,
            procurementNav,
            analyticsNav
        ]

        window.rootViewController = tabBarController
        window.makeKeyAndVisible()

        UIView.transition(
            with: window,
            duration: 0.35,
            options: .transitionCrossDissolve,
            animations: nil
        )
    }

    // MARK: - Child Coordinator Removal

    func childDidFinish(_ child: AnyObject?) {
        childCoordinators.removeAll { $0 === child }
    }
}
