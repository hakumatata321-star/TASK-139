import UIKit
import RxSwift

class TrainingCoordinator {

    // MARK: - Properties
    let navigationController: UINavigationController
    private let disposeBag = DisposeBag()

    // MARK: - Init

    init(navigationController: UINavigationController) {
        self.navigationController = navigationController
    }

    // MARK: - Start

    func start() {
        let viewModel = CourseListViewModel()
        let courseListVC = CourseListViewController(viewModel: viewModel)
        courseListVC.title = "Training"

        // Wire list-level navigation
        viewModel.courses
            .asObservable()
            .skip(1) // skip initial empty value
            .subscribe()
            .disposed(by: disposeBag)

        // Navigation from the list VC is handled by delegate/closure injected below
        courseListVC.onCourseSelected = { [weak self] courseId in
            self?.showCourseDetail(courseId: courseId)
        }
        courseListVC.onAddTapped = { [weak self] in
            self?.showCourseEditor(courseId: nil)
        }

        navigationController.setViewControllers([courseListVC], animated: false)
    }

    // MARK: - Course Detail

    func showCourseDetail(courseId: String) {
        let viewModel = CourseDetailViewModel(courseId: courseId)
        let detailVC = CourseDetailViewController(viewModel: viewModel)

        // Edit navigation
        viewModel.navigateToEdit
            .observe(on: MainScheduler.instance)
            .subscribe(onNext: { [weak self] id in
                self?.showCourseEditor(courseId: id)
            })
            .disposed(by: disposeBag)

        // Resource navigation
        viewModel.navigateToResource
            .withLatestFrom(viewModel.course.asObservable()) { resourceId, course -> Resource? in
                course?.chapters
                    .flatMap(\.resources)
                    .first(where: { $0.id == resourceId })
            }
            .compactMap { $0 }
            .observe(on: MainScheduler.instance)
            .subscribe(onNext: { [weak self] resource in
                self?.showResourceViewer(resource: resource)
            })
            .disposed(by: disposeBag)

        navigationController.pushViewController(detailVC, animated: true)
    }

    // MARK: - Course Editor

    func showCourseEditor(courseId: String? = nil) {
        let viewModel = CourseEditorViewModel(courseId: courseId)
        let editorVC = CourseEditorViewController(viewModel: viewModel)
        editorVC.title = courseId == nil ? "New Course" : "Edit Course"

        // Chapter addition
        viewModel.addChapterRequested
            .observe(on: MainScheduler.instance)
            .subscribe(onNext: { [weak self] in
                // courseId is available only after creation; for new courses
                // we wait for saveSuccess to emit the id
            })
            .disposed(by: disposeBag)

        viewModel.saveSuccess
            .observe(on: MainScheduler.instance)
            .subscribe(onNext: { [weak self] course in
                // If this was a create flow, pop back to the detail view for the new course
                if courseId == nil {
                    self?.navigationController.popViewController(animated: true)
                    self?.showCourseDetail(courseId: course.id)
                } else {
                    self?.navigationController.popViewController(animated: true)
                }
            })
            .disposed(by: disposeBag)

        // Wire add-chapter from editor
        editorVC.onAddChapterTapped = { [weak self] (cId: String) in
            self?.showChapterEditor(courseId: cId, chapterId: nil)
        }

        navigationController.pushViewController(editorVC, animated: true)
    }

    // MARK: - Chapter Editor

    func showChapterEditor(courseId: String, chapterId: String?) {
        let chapterEditorVC = ChapterEditorViewController(courseId: courseId, chapterId: chapterId)
        chapterEditorVC.title = chapterId == nil ? "New Chapter" : "Edit Chapter"

        chapterEditorVC.onAddResourceTapped = { [weak self] (cId, chapId) in
            self?.showResourceEditor(courseId: cId, chapterId: chapId)
        }

        navigationController.pushViewController(chapterEditorVC, animated: true)
    }

    // MARK: - Resource Viewer

    func showResourceViewer(resource: Resource) {
        let viewerVC = ResourceViewerViewController(resource: resource)
        viewerVC.title = resource.title
        navigationController.pushViewController(viewerVC, animated: true)
    }

    // MARK: - Resource Editor (internal helper)

    private func showResourceEditor(courseId: String, chapterId: String) {
        let resourceEditorVC = ResourceEditorViewController(courseId: courseId, chapterId: chapterId)
        resourceEditorVC.title = "Add Resource"
        navigationController.pushViewController(resourceEditorVC, animated: true)
    }
}
