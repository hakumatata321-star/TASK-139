import UIKit
import RxSwift

class AnalyticsCoordinator {

    // MARK: - Properties
    let navigationController: UINavigationController
    private let disposeBag = DisposeBag()

    // MARK: - Init

    init(navigationController: UINavigationController) {
        self.navigationController = navigationController
    }

    // MARK: - Start

    func start() {
        let viewModel = DashboardViewModel()
        let dashboardVC = DashboardViewController(viewModel: viewModel)
        dashboardVC.title = "Analytics"

        // Export action: present a share sheet with the exported data
        viewModel.exportData
            .observe(on: MainScheduler.instance)
            .subscribe(onNext: { [weak self] data in
                self?.showExportSheet(data: data, from: dashboardVC)
            })
            .disposed(by: disposeBag)

        // Wire navigation to course metrics from the dashboard
        dashboardVC.onCourseMetricsTapped = { [weak self] courseId in
            self?.showCourseMetrics(courseId: courseId)
        }

        // Wire export tapped from nav bar
        dashboardVC.onExportTapped = {
            viewModel.exportTapped.onNext(())
        }

        navigationController.setViewControllers([dashboardVC], animated: false)
    }

    // MARK: - Course Metrics

    func showCourseMetrics(courseId: String) {
        let courseMetricsVC = CourseMetricsViewController(courseId: courseId)
        courseMetricsVC.title = "Course Metrics"
        navigationController.pushViewController(courseMetricsVC, animated: true)
    }

    // MARK: - Export

    func showExport() {
        // Trigger export via the current dashboard view model
        // The exportData observable from DashboardViewModel drives the share sheet
        // This public entry point is for external/coordinator-level triggers
        guard let dashboardVC = navigationController.viewControllers.first as? DashboardViewController else {
            return
        }
        dashboardVC.viewModel.exportTapped.onNext(())
    }

    // MARK: - Private: Share Sheet

    private func showExportSheet(data: Data, from presenter: UIViewController) {
        // Write data to a temp file for sharing
        let tempURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("MeridianOps_Analytics_\(Date().timeIntervalSince1970).csv")

        do {
            try data.write(to: tempURL, options: .atomic)
        } catch {
            // If we can't write the file, share raw data object
            let activityVC = UIActivityViewController(
                activityItems: [data],
                applicationActivities: nil
            )
            presenter.present(activityVC, animated: true)
            return
        }

        let activityVC = UIActivityViewController(
            activityItems: [tempURL],
            applicationActivities: nil
        )
        activityVC.completionWithItemsHandler = { _, _, _, _ in
            // Clean up temp file after share
            try? FileManager.default.removeItem(at: tempURL)
        }

        if let popover = activityVC.popoverPresentationController {
            popover.sourceView = presenter.view
            popover.sourceRect = CGRect(
                x: presenter.view.bounds.midX,
                y: presenter.view.bounds.midY,
                width: 0,
                height: 0
            )
            popover.permittedArrowDirections = []
        }

        presenter.present(activityVC, animated: true)
    }
}
