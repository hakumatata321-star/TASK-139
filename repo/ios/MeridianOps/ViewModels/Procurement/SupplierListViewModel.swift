import Foundation
import RxSwift
import RxCocoa

class SupplierListViewModel {

    // MARK: - Inputs
    let searchText = BehaviorRelay<String>(value: "")
    let statusFilter = BehaviorRelay<SupplierStatus?>(value: nil)
    let refreshTrigger = PublishSubject<Void>()
    let addTapped = PublishSubject<Void>()
    let selectedSupplier = PublishSubject<String>() // supplierId

    // MARK: - Outputs
    let suppliers: Driver<[Supplier]>
    let isLoading: Driver<Bool>
    let error: Observable<String>
    /// Fired when "Add" is tapped — coordinators listen for navigation
    let navigateToAdd: Observable<Void>
    /// Fired with supplierId when a row is selected
    let navigateToDetail: Observable<String>

    // MARK: - Private
    private let disposeBag = DisposeBag()
    private let supplierRepository = SupplierRepository.shared

    private let isLoadingRelay = BehaviorRelay<Bool>(value: false)
    private let errorSubject = PublishSubject<String>()

    init() {
        isLoading = isLoadingRelay.asDriver()
        error = errorSubject.asObservable()
        navigateToAdd = addTapped.asObservable()
        navigateToDetail = selectedSupplier.asObservable()

        let trigger = Observable.merge(Observable.just(()), refreshTrigger.asObservable())
        let loadingRelay = isLoadingRelay
        let errSubject = errorSubject
        let repo = supplierRepository

        let allSuppliers = trigger
            .do(onNext: { loadingRelay.accept(true) })
            .flatMapLatest { _ -> Observable<[Supplier]> in
                return repo.observeAll()
                    .do(onNext: { _ in loadingRelay.accept(false) })
                    .catch { err in
                        loadingRelay.accept(false)
                        errSubject.onNext(err.localizedDescription)
                        return Observable.just([])
                    }
            }
            .share(replay: 1)

        suppliers = Observable.combineLatest(allSuppliers, searchText, statusFilter) {
            all, search, status -> [Supplier] in
            var filtered = all

            if let status = status {
                filtered = filtered.filter { $0.status == status }
            }

            let trimmed = search.trimmingCharacters(in: .whitespaces)
            if !trimmed.isEmpty {
                let lower = trimmed.lowercased()
                filtered = filtered.filter {
                    $0.name.lowercased().contains(lower) ||
                    $0.contactName.lowercased().contains(lower)
                }
            }

            return filtered.sorted { $0.name < $1.name }
        }
        .distinctUntilChanged { $0.map(\.id) == $1.map(\.id) }
        .asDriver(onErrorJustReturn: [])
    }
}
