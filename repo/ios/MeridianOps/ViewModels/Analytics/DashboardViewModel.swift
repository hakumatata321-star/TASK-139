import Foundation
import RxSwift
import RxCocoa

class DashboardViewModel {

    // MARK: - Inputs
    let dateRangeChanged = PublishSubject<(start: Date, end: Date)>()
    let refreshTrigger = PublishSubject<Void>()
    let exportTapped = PublishSubject<Void>()

    // MARK: - Outputs
    let metrics: Driver<DashboardMetrics>
    let isLoading: Driver<Bool>
    let exportData: Observable<Data>
    let error: Observable<String>

    // MARK: - Private
    private let disposeBag = DisposeBag()
    private let analyticsRepository = AnalyticsRepository.shared

    private let isLoadingRelay = BehaviorRelay<Bool>(value: false)
    private let exportDataSubject = PublishSubject<Data>()
    private let errorSubject = PublishSubject<String>()

    /// Default date range: last 30 days up to today
    private let dateRangeRelay: BehaviorRelay<(start: Date, end: Date)>

    init() {
        let now = Date()
        let defaultStart = Calendar.current.date(byAdding: .day, value: -30, to: now) ?? now
        dateRangeRelay = BehaviorRelay(value: (start: defaultStart, end: now))

        isLoading = isLoadingRelay.asDriver()
        exportData = exportDataSubject.asObservable()
        error = errorSubject.asObservable()

        // Forward incoming date range changes to relay
        dateRangeChanged
            .bind(to: dateRangeRelay)
            .disposed(by: disposeBag)

        // Merge initial load and manual refresh, then fetch metrics for current date range
        let trigger = Observable.merge(Observable.just(()), refreshTrigger.asObservable())

        let loadingRelay = isLoadingRelay
        let errSubject = errorSubject
        let repo = analyticsRepository

        let metricsStream = Observable.combineLatest(trigger, dateRangeRelay) { _, range in range }
            .do(onNext: { _ in loadingRelay.accept(true) })
            .flatMapLatest { range -> Observable<DashboardMetrics> in
                return repo.fetchMetrics(start: range.start, end: range.end)
                    .do(onNext: { _ in loadingRelay.accept(false) })
                    .catch { err in
                        loadingRelay.accept(false)
                        errSubject.onNext(err.localizedDescription)
                        return Observable.empty()
                    }
            }
            .share(replay: 1)

        metrics = metricsStream
            .asDriver(onErrorDriveWith: .empty())

        bindExportTapped(metricsStream: metricsStream)
    }

    // MARK: - Export Binding

    private func bindExportTapped(metricsStream: Observable<DashboardMetrics>) {
        exportTapped
            .filter { [weak self] in self?.isLoadingRelay.value == false }
            .withLatestFrom(Observable.combineLatest(metricsStream, dateRangeRelay))
            .do(onNext: { [weak self] _ in self?.isLoadingRelay.accept(true) })
            .flatMapLatest { [weak self] (metrics, range) -> Observable<Result<Data, Error>> in
                guard let self = self else { return .empty() }
                return self.analyticsRepository.exportReport(
                    metrics: metrics,
                    start: range.start,
                    end: range.end
                )
                .map { Result<Data, Error>.success($0) }
                .catch { Observable.just(.failure($0)) }
            }
            .observe(on: MainScheduler.instance)
            .subscribe(onNext: { [weak self] result in
                guard let self = self else { return }
                self.isLoadingRelay.accept(false)
                switch result {
                case .success(let data):
                    self.exportDataSubject.onNext(data)
                case .failure(let err):
                    self.errorSubject.onNext(err.localizedDescription)
                }
            })
            .disposed(by: disposeBag)
    }
}
