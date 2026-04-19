import Foundation
import RxSwift
import RxCocoa

class CourseDetailViewModel {

    // MARK: - Inputs
    let publishTapped = PublishSubject<Void>()
    let archiveTapped = PublishSubject<Void>()
    let editTapped = PublishSubject<Void>()
    let resourceSelected = PublishSubject<String>()

    // MARK: - Outputs
    let course: Driver<Course?>
    let chapters: Driver<[Chapter]>
    let progress: Driver<[ResourceProgress]>
    let canEdit: Driver<Bool>
    let isLoading: Driver<Bool>
    let error: Observable<String>
    let navigateToEdit: Observable<String>
    let navigateToResource: Observable<String>
    let actionSuccess: Observable<Course>

    // MARK: - Private
    private let courseId: String
    private let disposeBag = DisposeBag()
    private let courseRepository = CourseRepository.shared
    private let authService = AuthService.shared

    private let isLoadingRelay = BehaviorRelay<Bool>(value: false)
    private let errorSubject = PublishSubject<String>()
    private let courseRelay = BehaviorRelay<Course?>(value: nil)
    private let navigateToEditSubject = PublishSubject<String>()
    private let actionSuccessSubject = PublishSubject<Course>()

    init(courseId: String) {
        self.courseId = courseId

        isLoading = isLoadingRelay.asDriver()
        error = errorSubject.asObservable()
        navigateToEdit = navigateToEditSubject.asObservable()
        navigateToResource = resourceSelected.asObservable()
        actionSuccess = actionSuccessSubject.asObservable()

        course = courseRelay.asDriver()

        chapters = courseRelay
            .map { $0.map { Array($0.chapters) } ?? [] }
            .asDriver(onErrorJustReturn: [])

        let userId = authService.currentUser?.id ?? ""
        let userRole = authService.currentUser?.role ?? .standardUser

        canEdit = courseRelay
            .map { [weak courseRepository] c -> Bool in
                guard let c = c, let repo = courseRepository else { return false }
                return repo.canEdit(courseId: c.id, userId: userId, userRole: userRole)
            }
            .asDriver(onErrorJustReturn: false)

        progress = courseRelay
            .compactMap { $0 }
            .map { [weak courseRepository] c -> [ResourceProgress] in
                return courseRepository?.getProgress(userId: userId, courseId: c.id) ?? []
            }
            .asDriver(onErrorJustReturn: [])

        loadCourse()
        bindPublishTapped()
        bindArchiveTapped()
        bindEditTapped()
    }

    // MARK: - Load

    private func loadCourse() {
        let c = courseRepository.getById(courseId)
        courseRelay.accept(c)
    }

    // MARK: - Action Bindings

    private func bindPublishTapped() {
        publishTapped
            .filter { [weak self] in self?.isLoadingRelay.value == false }
            .withLatestFrom(canEdit.asObservable())
            .filter { $0 }
            .withLatestFrom(courseRelay)
            .compactMap { $0 }
            .filter { $0.status == .draft }
            .do(onNext: { [weak self] _ in self?.isLoadingRelay.accept(true) })
            .subscribe(onNext: { [weak self] course in
                guard let self = self else { return }
                do {
                    let actorId  = self.authService.currentUserId
                    let userRole = self.authService.currentUser?.role ?? .standardUser
                    try self.courseRepository.publish(course.id, byUserId: actorId, userRole: userRole)
                    let updated = self.courseRepository.getById(course.id)
                    self.isLoadingRelay.accept(false)
                    self.courseRelay.accept(updated)
                    if let updated = updated {
                        self.actionSuccessSubject.onNext(updated)
                    }
                } catch {
                    self.isLoadingRelay.accept(false)
                    self.errorSubject.onNext(error.localizedDescription)
                }
            })
            .disposed(by: disposeBag)
    }

    private func bindArchiveTapped() {
        archiveTapped
            .filter { [weak self] in self?.isLoadingRelay.value == false }
            .withLatestFrom(canEdit.asObservable())
            .filter { $0 }
            .withLatestFrom(courseRelay)
            .compactMap { $0 }
            .filter { $0.status != .archived }
            .do(onNext: { [weak self] _ in self?.isLoadingRelay.accept(true) })
            .subscribe(onNext: { [weak self] course in
                guard let self = self else { return }
                do {
                    let actorId  = self.authService.currentUserId
                    let userRole = self.authService.currentUser?.role ?? .standardUser
                    try self.courseRepository.archive(course.id, byUserId: actorId, userRole: userRole)
                    let updated = self.courseRepository.getById(course.id)
                    self.isLoadingRelay.accept(false)
                    self.courseRelay.accept(updated)
                    if let updated = updated {
                        self.actionSuccessSubject.onNext(updated)
                    }
                } catch {
                    self.isLoadingRelay.accept(false)
                    self.errorSubject.onNext(error.localizedDescription)
                }
            })
            .disposed(by: disposeBag)
    }

    private func bindEditTapped() {
        editTapped
            .withLatestFrom(canEdit.asObservable())
            .filter { $0 }
            .map { [weak self] _ in self?.courseId ?? "" }
            .filter { !$0.isEmpty }
            .bind(to: navigateToEditSubject)
            .disposed(by: disposeBag)
    }
}
