import UIKit
import RxSwift

class ProcurementCoordinator {

    // MARK: - Properties
    let navigationController: UINavigationController
    private let disposeBag = DisposeBag()

    // MARK: - Init

    init(navigationController: UINavigationController) {
        self.navigationController = navigationController
    }

    // MARK: - Start

    func start() {
        let viewModel = SupplierListViewModel()
        let supplierListVC = SupplierListViewController(viewModel: viewModel)
        supplierListVC.title = "Suppliers"

        // Add new supplier
        viewModel.navigateToAdd
            .observe(on: MainScheduler.instance)
            .subscribe(onNext: { [weak self] in
                self?.showSupplierDetail(supplierId: nil)
            })
            .disposed(by: disposeBag)

        // Select existing supplier
        viewModel.navigateToDetail
            .observe(on: MainScheduler.instance)
            .subscribe(onNext: { [weak self] supplierId in
                self?.showSupplierDetail(supplierId: supplierId)
            })
            .disposed(by: disposeBag)

        // Wire nav bar PO list button
        supplierListVC.onPOListTapped = { [weak self] in
            self?.showPOList()
        }

        navigationController.setViewControllers([supplierListVC], animated: false)
    }

    // MARK: - Supplier Detail / Create

    func showSupplierDetail(supplierId: String?) {
        let supplierDetailVC = SupplierDetailViewController()
        supplierDetailVC.title = supplierId == nil ? "New Supplier" : "Supplier Detail"

        if let sId = supplierId {
            supplierDetailVC.onPOListTapped = { [weak self] _ in
                self?.showPOListForSupplier(supplierId: sId)
            }

            supplierDetailVC.onChangeLimitTapped = { [weak supplierDetailVC] in
                guard let vc = supplierDetailVC else { return }
                vc.requireStepUp(reason: StepUpReason.creditLimitChange.rawValue) {
                    guard let supplier = vc.supplier else { return }
                    let newLimit = supplier.creditLimit  // caller populates before tapping
                    let actorId  = AuthService.shared.currentUserId
                    try? SupplierRepository.shared.updateCreditLimit(
                        supplierId: sId,
                        newLimit: newLimit,
                        changedById: actorId
                    )
                }
            }
        }

        navigationController.pushViewController(supplierDetailVC, animated: true)
    }

    // MARK: - Purchase Order List

    func showPOList() {
        showPOListForSupplier(supplierId: nil)
    }

    private func showPOListForSupplier(supplierId: String?) {
        let viewModel = POListViewModel()
        if let supplierId = supplierId {
            viewModel.supplierFilter.accept(supplierId)
        }
        let poListVC = POListViewController(viewModel: viewModel)
        poListVC.title = "Purchase Orders"

        // Add new PO
        viewModel.navigateToAdd
            .observe(on: MainScheduler.instance)
            .subscribe(onNext: { [weak self] in
                self?.showPODetail(poId: nil)
            })
            .disposed(by: disposeBag)

        // Select existing PO
        viewModel.navigateToDetail
            .observe(on: MainScheduler.instance)
            .subscribe(onNext: { [weak self] poId in
                self?.showPODetail(poId: poId)
            })
            .disposed(by: disposeBag)

        navigationController.pushViewController(poListVC, animated: true)
    }

    // MARK: - PO Detail / Create

    func showPODetail(poId: String?) {
        let poDetailVC = PODetailViewController()
        poDetailVC.title = poId == nil ? "New Purchase Order" : "PO Detail"

        if let pId = poId {
            poDetailVC.onReceivingTapped = { [weak self] _ in
                self?.showReceiving(poId: pId)
            }
        }

        navigationController.pushViewController(poDetailVC, animated: true)
    }

    // MARK: - Receiving

    func showReceiving(poId: String) {
        let receivingVC = ReceivingViewController(poId: poId)
        receivingVC.title = "Receive Goods"
        navigationController.pushViewController(receivingVC, animated: true)
    }

    // MARK: - Returns

    func showReturnsList() {
        let returnsVC = ReturnsListViewController()
        returnsVC.title = "Returns"
        navigationController.pushViewController(returnsVC, animated: true)
    }

    // MARK: - AP Report

    func showAPReport() {
        let apReportVC = APReportViewController()
        apReportVC.title = "Accounts Payable"
        navigationController.pushViewController(apReportVC, animated: true)
    }
}
