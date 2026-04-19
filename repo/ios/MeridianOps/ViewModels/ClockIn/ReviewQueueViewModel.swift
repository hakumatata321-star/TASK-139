import Foundation
import RxSwift
import RxCocoa

class ReviewQueueViewModel {

    // MARK: - Inputs
    let approveTapped = PublishSubject<(clockInId: String, notes: String)>()
    let rejectTapped = PublishSubject<(clockInId: String, notes: String)>()
    let refreshTrigger = PublishSubject<Void>()

    // MARK: - Outputs
    let pendingReviews: Driver<[ClockIn]>
    let isLoading: Driver<Bool>
    let actionSuccess: Observable<ReviewAction>
    let actionError: Observable<String>

    enum ReviewAction {
        case approved(clockInId: String)
        case rejected(clockInId: String)
    }

    // MARK: - Private
    private let disposeBag = DisposeBag()
    private let clockInRepository = ClockInRepository.shared
    private let authService = AuthService.shared

    private let isLoadingRelay = BehaviorRelay<Bool>(value: false)
    private let actionSuccessSubject = PublishSubject<ReviewAction>()
    private let actionErrorSubject = PublishSubject<String>()

    init() {
        isLoading = isLoadingRelay.asDriver()
        actionSuccess = actionSuccessSubject.asObservable()
        actionError = actionErrorSubject.asObservable()

        let trigger = Observable.merge(Observable.just(()), refreshTrigger.asObservable())
        let loadingRelay = isLoadingRelay
        let errSubject = actionErrorSubject
        let repo = clockInRepository

        pendingReviews = trigger
            .do(onNext: { loadingRelay.accept(true) })
            .flatMapLatest { _ -> Observable<[ClockIn]> in
                return repo.observePendingReviews()
                    .do(onNext: { _ in loadingRelay.accept(false) })
                    .catch { err in
                        loadingRelay.accept(false)
                        errSubject.onNext(err.localizedDescription)
                        return Observable.just([])
                    }
            }
            .asDriver(onErrorJustReturn: [])

        bindApproveTapped()
        bindRejectTapped()
    }

    // MARK: - Approve

    private func bindApproveTapped() {
        approveTapped
            .filter { [weak self] _ in self?.isLoadingRelay.value == false }
            .flatMapLatest { [weak self] (clockInId, notes) -> Observable<(String, Result<Void, Error>)> in
                guard let self = self else { return .empty() }
                guard let reviewerId = self.authService.currentUser?.id else {
                    return Observable.just((clockInId, .failure(
                        NSError(domain: "Review", code: 403,
                                userInfo: [NSLocalizedDescriptionKey: "Not authorized."]))))
                }
                return Observable.create { [weak self] observer in
                    guard let self = self else { observer.onCompleted(); return Disposables.create() }
                    do {
                        try self.clockInRepository.approve(clockInId, reviewerId: reviewerId, notes: notes)
                        observer.onNext((clockInId, .success(())))
                    } catch {
                        observer.onNext((clockInId, .failure(error)))
                    }
                    observer.onCompleted()
                    return Disposables.create()
                }
            }
            .observe(on: MainScheduler.instance)
            .subscribe(onNext: { [weak self] (clockInId, result) in
                guard let self = self else { return }
                switch result {
                case .success:
                    self.actionSuccessSubject.onNext(.approved(clockInId: clockInId))
                case .failure(let err):
                    self.actionErrorSubject.onNext(err.localizedDescription)
                }
            })
            .disposed(by: disposeBag)
    }

    // MARK: - Reject

    private func bindRejectTapped() {
        rejectTapped
            .flatMapLatest { [weak self] (clockInId, notes) -> Observable<(String, Result<Void, Error>)> in
                guard let self = self else { return .empty() }
                guard let reviewerId = self.authService.currentUser?.id else {
                    return Observable.just((clockInId, .failure(
                        NSError(domain: "Review", code: 403,
                                userInfo: [NSLocalizedDescriptionKey: "Not authorized."]))))
                }
                return Observable.create { [weak self] observer in
                    guard let self = self else { observer.onCompleted(); return Disposables.create() }
                    do {
                        try self.clockInRepository.reject(clockInId, reviewerId: reviewerId, notes: notes)
                        observer.onNext((clockInId, .success(())))
                    } catch {
                        observer.onNext((clockInId, .failure(error)))
                    }
                    observer.onCompleted()
                    return Disposables.create()
                }
            }
            .observe(on: MainScheduler.instance)
            .subscribe(onNext: { [weak self] (clockInId, result) in
                guard let self = self else { return }
                switch result {
                case .success:
                    self.actionSuccessSubject.onNext(.rejected(clockInId: clockInId))
                case .failure(let err):
                    self.actionErrorSubject.onNext(err.localizedDescription)
                }
            })
            .disposed(by: disposeBag)
    }
}
