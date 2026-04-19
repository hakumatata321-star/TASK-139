import Foundation
import RxSwift
import RxCocoa

class CourseEditorViewModel {

    // MARK: - Inputs
    let title = BehaviorRelay<String>(value: "")
    let descriptionText = BehaviorRelay<String>(value: "")
    let releaseRoles = BehaviorRelay<[String]>(value: [])
    let releaseOUs = BehaviorRelay<[String]>(value: [])
    let tagSite = BehaviorRelay<String>(value: "")
    let tagDepartment = BehaviorRelay<String>(value: "")
    let changeNote = BehaviorRelay<String>(value: "")
    let saveTapped = PublishSubject<Void>()
    let addChapterTapped = PublishSubject<Void>()
    let addResourceTapped = PublishSubject<String>()

    // MARK: - Outputs
    let isNewCourse: Bool
    let course: Driver<Course?>
    let chapters: Driver<[Chapter]>
    let isSaving: Driver<Bool>
    let saveSuccess: Observable<Course>
    let saveError: Observable<String>
    let addChapterRequested: Observable<Void>
    let addResourceRequested: Observable<String>

    // MARK: - Private
    private let courseId: String?
    private let disposeBag = DisposeBag()
    private let courseRepository = CourseRepository.shared
    private let authService = AuthService.shared

    private let isSavingRelay = BehaviorRelay<Bool>(value: false)
    private let saveSuccessSubject = PublishSubject<Course>()
    private let saveErrorSubject = PublishSubject<String>()
    private let courseRelay = BehaviorRelay<Course?>(value: nil)
    private let chaptersRelay = BehaviorRelay<[Chapter]>(value: [])

    init(courseId: String? = nil) {
        self.courseId = courseId
        self.isNewCourse = (courseId == nil)

        isSaving = isSavingRelay.asDriver()
        saveSuccess = saveSuccessSubject.asObservable()
        saveError = saveErrorSubject.asObservable()
        addChapterRequested = addChapterTapped.asObservable()
        addResourceRequested = addResourceTapped.asObservable()

        course = courseRelay.asDriver()
        chapters = chaptersRelay.asDriver()

        if let id = courseId {
            loadCourse(id: id)
        }

        bindSaveTapped()
    }

    // MARK: - Load

    private func loadCourse(id: String) {
        guard let c = courseRepository.getById(id) else { return }
        courseRelay.accept(c)
        chaptersRelay.accept(Array(c.chapters))
        title.accept(c.title)
        descriptionText.accept(c.courseDescription)
        releaseRoles.accept(Array(c.releaseRoles))
        releaseOUs.accept(Array(c.releaseOUs))
        tagSite.accept(c.tagSite)
        tagDepartment.accept(c.tagDepartment)
    }

    // MARK: - Save Binding

    private func bindSaveTapped() {
        saveTapped
            .filter { [weak self] in self?.isSavingRelay.value == false }
            .withLatestFrom(
                Observable.combineLatest(title, descriptionText, releaseRoles, releaseOUs,
                                         tagSite, tagDepartment, changeNote)
            )
            .filter { title, _, _, _, _, _, _ in
                !title.trimmingCharacters(in: .whitespaces).isEmpty
            }
            .do(onNext: { [weak self] _ in self?.isSavingRelay.accept(true) })
            .subscribe(onNext: { [weak self] (ttl, desc, roles, ous, site, dept, note) in
                guard let self = self else { return }
                let tags = TagSet(site: site, department: dept)
                let actorId = self.authService.currentUserId
                do {
                    let saved: Course
                    if let cid = self.courseId {
                        try self.courseRepository.update(
                            cid,
                            title: ttl,
                            description: desc,
                            releaseRoles: roles,
                            releaseOUs: ous,
                            changeNote: note,
                            updatedById: actorId
                        )
                        guard let updated = self.courseRepository.getById(cid) else { return }
                        saved = updated
                    } else {
                        saved = try self.courseRepository.create(
                            title: ttl,
                            description: desc,
                            authorId: actorId,
                            releaseRoles: roles,
                            releaseOUs: ous,
                            tags: tags
                        )
                    }
                    self.isSavingRelay.accept(false)
                    self.courseRelay.accept(saved)
                    self.chaptersRelay.accept(Array(saved.chapters))
                    self.saveSuccessSubject.onNext(saved)
                } catch {
                    self.isSavingRelay.accept(false)
                    self.saveErrorSubject.onNext(error.localizedDescription)
                }
            })
            .disposed(by: disposeBag)
    }
}
