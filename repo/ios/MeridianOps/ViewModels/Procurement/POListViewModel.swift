import Foundation
import RxSwift
import RxCocoa

class POListViewModel {

    // MARK: - Inputs
    let statusFilter = BehaviorRelay<POStatus?>(value: nil)
    let supplierFilter = BehaviorRelay<String?>(value: nil) // supplierId
    let refreshTrigger = PublishSubject<Void>()
    let addTapped = PublishSubject<Void>()
    let selectedPO = PublishSubject<String>() // poId

    // MARK: - Outputs
    let purchaseOrders: Driver<[PurchaseOrder]>
    let isLoading: Driver<Bool>
    let totalValue: Driver<Double>
    let error: Observable<String>
    let navigateToAdd: Observable<Void>
    let navigateToDetail: Observable<String>

    // MARK: - Private
    private let disposeBag = DisposeBag()
    private let poRepository = PurchaseOrderRepository.shared

    private let isLoadingRelay = BehaviorRelay<Bool>(value: false)
    private let errorSubject = PublishSubject<String>()

    init() {
        isLoading = isLoadingRelay.asDriver()
        error = errorSubject.asObservable()
        navigateToAdd = addTapped.asObservable()
        navigateToDetail = selectedPO.asObservable()

        let trigger = Observable.merge(Observable.just(()), refreshTrigger.asObservable())
        let loadingRelay = isLoadingRelay
        let errSubject = errorSubject
        let repo = poRepository

        let allPOs = trigger
            .do(onNext: { loadingRelay.accept(true) })
            .flatMapLatest { _ -> Observable<[PurchaseOrder]> in
                return repo.observeAll(status: nil)
                    .do(onNext: { _ in loadingRelay.accept(false) })
                    .catch { err in
                        loadingRelay.accept(false)
                        errSubject.onNext(err.localizedDescription)
                        return Observable.just([])
                    }
            }
            .share(replay: 1)

        let filteredPOs = Observable.combineLatest(allPOs, statusFilter, supplierFilter) {
            all, status, supplierId -> [PurchaseOrder] in
            var filtered = all

            if let status = status {
                filtered = filtered.filter { $0.status == status }
            }
            if let supplierId = supplierId {
                filtered = filtered.filter { $0.supplierId == supplierId }
            }

            return filtered.sorted { $0.createdAt > $1.createdAt }
        }
        .share(replay: 1)

        purchaseOrders = filteredPOs
            .distinctUntilChanged { $0.map(\.id) == $1.map(\.id) }
            .asDriver(onErrorJustReturn: [])

        totalValue = filteredPOs
            .map { orders in orders.reduce(0.0) { $0 + $1.totalAmount } }
            .distinctUntilChanged()
            .asDriver(onErrorJustReturn: 0.0)
    }
}
