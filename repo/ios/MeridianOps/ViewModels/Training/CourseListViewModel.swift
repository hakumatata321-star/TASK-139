import Foundation
import RxSwift
import RxCocoa

class CourseListViewModel {

    // MARK: - Inputs
    let searchText = BehaviorRelay<String>(value: "")
    let statusFilter = BehaviorRelay<CourseStatus?>(value: nil)
    let tagFilter = BehaviorRelay<TagSet>(value: TagSet())
    let refreshTrigger = PublishSubject<Void>()

    // MARK: - Outputs
    let courses: Driver<[Course]>
    let isLoading: Driver<Bool>
    let error: Observable<String>

    // MARK: - Private
    private let disposeBag = DisposeBag()
    private let courseRepository = CourseRepository.shared
    private let authService = AuthService.shared

    private let isLoadingRelay = BehaviorRelay<Bool>(value: false)
    private let errorSubject = PublishSubject<String>()

    init() {
        isLoading = isLoadingRelay.asDriver()
        error = errorSubject.asObservable()

        let triggerStream = Observable.merge(
            Observable.just(()),
            refreshTrigger.asObservable()
        )

        let loadingRelay = isLoadingRelay
        let errSubject = errorSubject
        let repo = courseRepository
        let auth = authService

        let user = auth.currentUser
        let userId = user?.id ?? ""
        let role = user?.role ?? .standardUser
        let ou = user?.organizationalUnit ?? ""

        let allCoursesStream = triggerStream
            .do(onNext: { loadingRelay.accept(true) })
            .flatMapLatest { _ -> Observable<[Course]> in
                return repo.observeCourses(forUserId: userId, role: role, ou: ou)
                    .do(onNext: { _ in loadingRelay.accept(false) })
                    .catch { err in
                        loadingRelay.accept(false)
                        errSubject.onNext(err.localizedDescription)
                        return Observable.just([])
                    }
            }
            .share(replay: 1)

        courses = Observable.combineLatest(
            allCoursesStream,
            searchText,
            statusFilter,
            tagFilter
        ) { allCourses, search, status, tags -> [Course] in
            var filtered = allCourses

            if let status = status {
                filtered = filtered.filter { $0.status == status }
            }

            if !tags.isEmpty {
                filtered = filtered.filter { tags.isSubset(of: $0) }
            }

            let trimmed = search.trimmingCharacters(in: .whitespaces)
            if !trimmed.isEmpty {
                let lower = trimmed.lowercased()
                filtered = filtered.filter {
                    $0.title.lowercased().contains(lower) ||
                    $0.courseDescription.lowercased().contains(lower)
                }
            }

            return filtered
        }
        .distinctUntilChanged { $0.map(\.id) == $1.map(\.id) }
        .asDriver(onErrorJustReturn: [])
    }
}
