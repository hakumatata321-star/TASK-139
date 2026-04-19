import UIKit
import RxSwift

class ClockInCoordinator {

    // MARK: - Properties
    let navigationController: UINavigationController
    private let authService = AuthService.shared
    private let disposeBag = DisposeBag()

    // MARK: - Init

    init(navigationController: UINavigationController) {
        self.navigationController = navigationController
    }

    // MARK: - Start

    func start() {
        let viewModel = ClockInViewModel()
        let clockInVC = ClockInViewController(viewModel: viewModel)
        clockInVC.title = "Clock In"

        // Wire navigation to history
        clockInVC.onHistoryTapped = { [weak self] in
            self?.showHistory()
        }

        // Wire successful clock-in to detail view
        viewModel.clockInResult
            .observe(on: MainScheduler.instance)
            .subscribe(onNext: { [weak self] clockIn in
                self?.showClockInDetail(clockInId: clockIn.id)
            })
            .disposed(by: disposeBag)

        // Show review queue button only for admin users
        if authService.currentUser?.role.isAdmin == true {
            clockInVC.onReviewQueueTapped = { [weak self] in
                self?.showReviewQueue()
            }
        }

        navigationController.setViewControllers([clockInVC], animated: false)
    }

    // MARK: - History

    func showHistory() {
        let historyVC = ClockInHistoryViewController()
        historyVC.title = "Clock-In History"

        historyVC.onSelectClockIn = { [weak self] clockIn in
            self?.showClockInDetail(clockInId: clockIn.id)
        }

        navigationController.pushViewController(historyVC, animated: true)
    }

    // MARK: - Clock-In Detail

    func showClockInDetail(clockInId: String) {
        let detailVC = ClockInDetailViewController(clockInId: clockInId)
        detailVC.title = "Clock-In Detail"
        navigationController.pushViewController(detailVC, animated: true)
    }

    // MARK: - Review Queue (Admin only)

    func showReviewQueue() {
        guard authService.currentUser?.role.isAdmin == true else { return }

        let viewModel = ReviewQueueViewModel()
        let reviewVC = ReviewQueueViewController(viewModel: viewModel)
        reviewVC.title = "Review Queue"

        // After an action, stay on the review queue (live data updates automatically)
        viewModel.actionSuccess
            .observe(on: MainScheduler.instance)
            .subscribe(onNext: { action in
                switch action {
                case .approved(let id):
                    print("[ClockInCoordinator] Approved clock-in: \(id)")
                case .rejected(let id):
                    print("[ClockInCoordinator] Rejected clock-in: \(id)")
                }
            })
            .disposed(by: disposeBag)

        navigationController.pushViewController(reviewVC, animated: true)
    }
}
