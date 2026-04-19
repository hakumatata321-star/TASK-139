import UIKit
import RxSwift
import RxCocoa

final class CourseEditorViewController: UIViewController {

    // MARK: - ViewModel

    private let viewModel: CourseEditorViewModel

    // MARK: - Coordinator Callbacks

    var onAddChapterTapped: ((String) -> Void)?

    // MARK: - Dispose Bag

    private let disposeBag = DisposeBag()

    // MARK: - State

    private var chapters: [Chapter] = []
    private var selectedRoles: Set<UserRole> = []
    private static let allRoles: [UserRole] = [.standardUser, .contentEditor, .administrator]

    // MARK: - UI Elements

    private let scrollView: UIScrollView = {
        let sv = UIScrollView()
        sv.translatesAutoresizingMaskIntoConstraints = false
        sv.alwaysBounceVertical = true
        return sv
    }()

    private let contentView: UIView = {
        let v = UIView()
        v.translatesAutoresizingMaskIntoConstraints = false
        return v
    }()

    private let formStack: UIStackView = {
        let sv = UIStackView()
        sv.translatesAutoresizingMaskIntoConstraints = false
        sv.axis    = .vertical
        sv.spacing = 20
        return sv
    }()

    // Title
    private let titleField: UITextField = {
        let tf = UITextField()
        tf.translatesAutoresizingMaskIntoConstraints = false
        tf.placeholder             = "Course Title"
        tf.borderStyle             = .roundedRect
        tf.font                    = UIFont.preferredFont(forTextStyle: .title3)
        tf.adjustsFontForContentSizeCategory = true
        tf.returnKeyType           = .next
        tf.clearButtonMode         = .whileEditing
        tf.heightAnchor.constraint(greaterThanOrEqualToConstant: 44).isActive = true
        return tf
    }()

    // Description
    private let descriptionLabel = CourseEditorViewController.makeSectionLabel("Description")
    private let descriptionTextView: UITextView = {
        let tv = UITextView()
        tv.translatesAutoresizingMaskIntoConstraints = false
        tv.font                              = UIFont.preferredFont(forTextStyle: .body)
        tv.adjustsFontForContentSizeCategory = true
        tv.textColor                         = .label
        tv.backgroundColor                   = .secondarySystemGroupedBackground
        tv.layer.cornerRadius                = 8
        tv.layer.masksToBounds               = true
        tv.isScrollEnabled                   = false
        tv.textContainerInset                = UIEdgeInsets(top: 10, left: 8, bottom: 10, right: 8)
        return tv
    }()
    private let descriptionPlaceholder: UILabel = {
        let lbl = UILabel()
        lbl.translatesAutoresizingMaskIntoConstraints = false
        lbl.text      = "Course description…"
        lbl.font      = UIFont.preferredFont(forTextStyle: .body)
        lbl.textColor = .tertiaryLabel
        lbl.isUserInteractionEnabled = false
        return lbl
    }()

    // Release Roles
    private let rolesLabel = CourseEditorViewController.makeSectionLabel("Release Roles")
    private var roleCheckboxes: [UIButton] = []
    private let rolesStack: UIStackView = {
        let sv = UIStackView()
        sv.axis    = .vertical
        sv.spacing = 8
        return sv
    }()

    // Release OUs
    private let ouLabel = CourseEditorViewController.makeSectionLabel("Release Organizational Units")
    private let ouField: UITextField = {
        let tf = UITextField()
        tf.translatesAutoresizingMaskIntoConstraints = false
        tf.placeholder             = "Comma-separated OUs (e.g. Engineering, HR)"
        tf.borderStyle             = .roundedRect
        tf.font                    = UIFont.preferredFont(forTextStyle: .body)
        tf.adjustsFontForContentSizeCategory = true
        tf.autocapitalizationType  = .words
        tf.returnKeyType           = .next
        tf.heightAnchor.constraint(greaterThanOrEqualToConstant: 44).isActive = true
        return tf
    }()

    // Tags
    private let tagsLabel = CourseEditorViewController.makeSectionLabel("Tags")
    private let tagSiteField   = CourseEditorViewController.makeTagField(placeholder: "Site tag")
    private let tagDeptField   = CourseEditorViewController.makeTagField(placeholder: "Department tag")

    // Change Note
    private let changeNoteLabel = CourseEditorViewController.makeSectionLabel("Change Note (required for regulated updates)")
    private let changeNoteField: UITextField = {
        let tf = UITextField()
        tf.translatesAutoresizingMaskIntoConstraints = false
        tf.placeholder             = "Describe what changed…"
        tf.borderStyle             = .roundedRect
        tf.font                    = UIFont.preferredFont(forTextStyle: .body)
        tf.adjustsFontForContentSizeCategory = true
        tf.heightAnchor.constraint(greaterThanOrEqualToConstant: 44).isActive = true
        return tf
    }()

    // Chapters
    private let chaptersSectionLabel = CourseEditorViewController.makeSectionLabel("Chapters")
    private let addChapterButton: UIButton = {
        var config                    = UIButton.Configuration.tinted()
        config.title                  = "Add Chapter"
        config.image                  = UIImage(systemName: "plus.circle")
        config.imagePlacement         = .leading
        config.cornerStyle            = .medium
        let btn                       = UIButton(configuration: config)
        btn.translatesAutoresizingMaskIntoConstraints = false
        btn.heightAnchor.constraint(greaterThanOrEqualToConstant: 44).isActive = true
        return btn
    }()

    private let chaptersStack: UIStackView = {
        let sv = UIStackView()
        sv.translatesAutoresizingMaskIntoConstraints = false
        sv.axis    = .vertical
        sv.spacing = 8
        return sv
    }()

    // Save button
    private let saveButton: UIButton = {
        var config                    = UIButton.Configuration.filled()
        config.title                  = "Save Course"
        config.cornerStyle            = .medium
        config.baseBackgroundColor    = UIColor(named: "AccentColor") ?? .systemBlue
        let btn                       = UIButton(configuration: config)
        btn.translatesAutoresizingMaskIntoConstraints = false
        btn.heightAnchor.constraint(greaterThanOrEqualToConstant: 50).isActive = true
        return btn
    }()

    private let activityIndicator: UIActivityIndicatorView = {
        let ai = UIActivityIndicatorView(style: .medium)
        ai.translatesAutoresizingMaskIntoConstraints = false
        ai.hidesWhenStopped = true
        return ai
    }()

    // MARK: - Init

    init(viewModel: CourseEditorViewModel) {
        self.viewModel = viewModel
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) not supported") }

    // MARK: - Factory helpers

    private static func makeSectionLabel(_ text: String) -> UILabel {
        let lbl = UILabel()
        lbl.text                              = text
        lbl.font                              = UIFont.systemFont(ofSize: 14, weight: .semibold)
        lbl.adjustsFontForContentSizeCategory = true
        lbl.textColor                         = .secondaryLabel
        return lbl
    }

    private static func makeTagField(placeholder: String) -> UITextField {
        let tf = UITextField()
        tf.translatesAutoresizingMaskIntoConstraints = false
        tf.placeholder             = placeholder
        tf.borderStyle             = .roundedRect
        tf.font                    = UIFont.preferredFont(forTextStyle: .body)
        tf.adjustsFontForContentSizeCategory = true
        tf.autocapitalizationType  = .words
        tf.heightAnchor.constraint(greaterThanOrEqualToConstant: 44).isActive = true
        return tf
    }

    // MARK: - Lifecycle

    override func loadView() {
        super.loadView()
        view.backgroundColor = .systemGroupedBackground
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        navigationItem.largeTitleDisplayMode = .never
        setupUI()
        setupConstraints()
        setupKeyboard()
        bindViewModel()
    }

    // MARK: - Setup

    private func setupUI() {
        setupRoleCheckboxes()
        setupDescriptionPlaceholder()

        let tagFieldsStack = UIStackView(arrangedSubviews: [tagSiteField, tagDeptField])
        tagFieldsStack.axis    = .vertical
        tagFieldsStack.spacing = 12

        let chapterHeaderRow = UIStackView(arrangedSubviews: [chaptersSectionLabel, addChapterButton])
        chapterHeaderRow.axis      = .horizontal
        chapterHeaderRow.alignment = .center

        [titleField,
         makeDivider(),
         descriptionLabel, descriptionTextView,
         makeDivider(),
         rolesLabel, rolesStack,
         makeDivider(),
         ouLabel, ouField,
         makeDivider(),
         tagsLabel, tagFieldsStack,
         makeDivider(),
         changeNoteLabel, changeNoteField,
         makeDivider(),
         chapterHeaderRow, chaptersStack,
         makeDivider(),
         saveButton, activityIndicator
        ].forEach { formStack.addArrangedSubview($0) }

        contentView.addSubview(formStack)
        scrollView.addSubview(contentView)
        view.addSubview(scrollView)
    }

    private func setupDescriptionPlaceholder() {
        descriptionTextView.addSubview(descriptionPlaceholder)
        NSLayoutConstraint.activate([
            descriptionPlaceholder.topAnchor.constraint(equalTo: descriptionTextView.topAnchor, constant: 10),
            descriptionPlaceholder.leadingAnchor.constraint(equalTo: descriptionTextView.leadingAnchor, constant: 12)
        ])
        descriptionTextView.delegate = self
        descriptionTextView.heightAnchor.constraint(greaterThanOrEqualToConstant: 100).isActive = true
    }

    private func setupRoleCheckboxes() {
        rolesStack.arrangedSubviews.forEach { $0.removeFromSuperview() }
        roleCheckboxes.removeAll()

        let roleNames: [String] = ["Standard User", "Content Editor", "Administrator"]
        let roles = CourseEditorViewController.allRoles

        for (i, role) in roles.enumerated() {
            let btn = UIButton(type: .system)
            btn.translatesAutoresizingMaskIntoConstraints = false
            btn.contentHorizontalAlignment = .left
            btn.tag                        = i
            btn.setTitle("  \(roleNames[i])", for: .normal)
            btn.setImage(UIImage(systemName: "square"), for: .normal)
            btn.setImage(UIImage(systemName: "checkmark.square.fill"), for: .selected)
            btn.tintColor  = UIColor(named: "AccentColor") ?? .systemBlue
            btn.isSelected = selectedRoles.contains(role)
            btn.heightAnchor.constraint(greaterThanOrEqualToConstant: 44).isActive = true
            btn.addTarget(self, action: #selector(roleCheckboxTapped(_:)), for: .touchUpInside)
            btn.accessibilityLabel = "\(roleNames[i]) role"
            roleCheckboxes.append(btn)
            rolesStack.addArrangedSubview(btn)
        }
    }

    private func makeDivider() -> UIView {
        let v = UIView()
        v.translatesAutoresizingMaskIntoConstraints = false
        v.backgroundColor = .separator
        v.heightAnchor.constraint(equalToConstant: 0.5).isActive = true
        return v
    }

    private func setupConstraints() {
        let guide = view.safeAreaLayoutGuide

        NSLayoutConstraint.activate([
            scrollView.topAnchor.constraint(equalTo: guide.topAnchor),
            scrollView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            scrollView.bottomAnchor.constraint(equalTo: guide.bottomAnchor),

            contentView.topAnchor.constraint(equalTo: scrollView.topAnchor),
            contentView.leadingAnchor.constraint(equalTo: scrollView.leadingAnchor),
            contentView.trailingAnchor.constraint(equalTo: scrollView.trailingAnchor),
            contentView.bottomAnchor.constraint(equalTo: scrollView.bottomAnchor),
            contentView.widthAnchor.constraint(equalTo: scrollView.widthAnchor),

            formStack.topAnchor.constraint(equalTo: contentView.topAnchor, constant: 20),
            formStack.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 20),
            formStack.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -20),
            formStack.bottomAnchor.constraint(equalTo: contentView.bottomAnchor, constant: -40)
        ])
    }

    // MARK: - Keyboard

    private func setupKeyboard() {
        let tap = UITapGestureRecognizer(target: view, action: #selector(UIView.endEditing(_:)))
        tap.cancelsTouchesInView = false
        view.addGestureRecognizer(tap)

        NotificationCenter.default.addObserver(self, selector: #selector(keyboardWillShow(_:)),
                                               name: UIResponder.keyboardWillShowNotification, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(keyboardWillHide(_:)),
                                               name: UIResponder.keyboardWillHideNotification, object: nil)
    }

    @objc private func keyboardWillShow(_ notification: Notification) {
        guard let frame = notification.userInfo?[UIResponder.keyboardFrameEndUserInfoKey] as? CGRect else { return }
        scrollView.contentInset.bottom = frame.height + 16
        scrollView.verticalScrollIndicatorInsets.bottom = frame.height
    }

    @objc private func keyboardWillHide(_ notification: Notification) {
        scrollView.contentInset.bottom = 0
        scrollView.verticalScrollIndicatorInsets.bottom = 0
    }

    // MARK: - Actions

    @objc private func roleCheckboxTapped(_ sender: UIButton) {
        let role = CourseEditorViewController.allRoles[sender.tag]
        sender.isSelected.toggle()
        if sender.isSelected {
            selectedRoles.insert(role)
        } else {
            selectedRoles.remove(role)
        }
        viewModel.releaseRoles.accept(Array(selectedRoles).map { $0.rawValue })
    }

    private func rebuildChapterList() {
        chaptersStack.arrangedSubviews.forEach { $0.removeFromSuperview() }
        guard !chapters.isEmpty else {
            let empty = UILabel()
            empty.text      = "No chapters yet. Tap 'Add Chapter' to begin."
            empty.font      = UIFont.preferredFont(forTextStyle: .callout)
            empty.textColor = .tertiaryLabel
            empty.numberOfLines = 0
            chaptersStack.addArrangedSubview(empty)
            return
        }
        for chapter in chapters {
            let lbl = UILabel()
            lbl.text      = "\u{25CF}  \(chapter.title)"
            lbl.font      = UIFont.preferredFont(forTextStyle: .body)
            lbl.textColor = .label
            lbl.numberOfLines = 0
            chaptersStack.addArrangedSubview(lbl)
        }
    }

    // MARK: - ViewModel Binding

    private func bindViewModel() {
        // Inputs
        titleField.rx.text.orEmpty
            .bind(to: viewModel.title)
            .disposed(by: disposeBag)

        descriptionTextView.rx.text.orEmpty
            .bind(to: viewModel.descriptionText)
            .disposed(by: disposeBag)

        ouField.rx.text.orEmpty
            .map { text -> [String] in
                text.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
            }
            .bind(to: viewModel.releaseOUs)
            .disposed(by: disposeBag)

        tagSiteField.rx.text.orEmpty
            .bind(to: viewModel.tagSite)
            .disposed(by: disposeBag)

        tagDeptField.rx.text.orEmpty
            .bind(to: viewModel.tagDepartment)
            .disposed(by: disposeBag)

        changeNoteField.rx.text.orEmpty
            .bind(to: viewModel.changeNote)
            .disposed(by: disposeBag)

        saveButton.rx.tap
            .bind(to: viewModel.saveTapped)
            .disposed(by: disposeBag)

        addChapterButton.rx.tap
            .subscribe(onNext: { [weak self] in
                guard let self = self else { return }
                if let courseId = self.currentCourseId() {
                    self.onAddChapterTapped?(courseId)
                } else {
                    let alert = UIAlertController(
                        title: "Save First",
                        message: "Please save the course before adding chapters.",
                        preferredStyle: .alert
                    )
                    alert.addAction(UIAlertAction(title: "OK", style: .default))
                    self.present(alert, animated: true)
                }
            })
            .disposed(by: disposeBag)

        // Populate fields when course loads
        viewModel.course
            .drive(onNext: { [weak self] course in
                guard let self = self, let course = course else { return }
                if self.titleField.text?.isEmpty == true || self.titleField.text == nil {
                    self.titleField.text = course.title
                }
                if self.descriptionTextView.text.isEmpty {
                    self.descriptionTextView.text = course.courseDescription
                    self.descriptionPlaceholder.isHidden = !course.courseDescription.isEmpty
                }
                let roleStrings = Array(course.releaseRoles)
                let roleValues  = roleStrings.compactMap { UserRole(rawValue: $0) }
                self.selectedRoles = Set(roleValues)
                self.updateRoleCheckboxes()

                let ous = Array(course.releaseOUs).joined(separator: ", ")
                if self.ouField.text?.isEmpty == true {
                    self.ouField.text = ous
                }
                if self.tagSiteField.text?.isEmpty == true {
                    self.tagSiteField.text = course.tagSite
                }
                if self.tagDeptField.text?.isEmpty == true {
                    self.tagDeptField.text = course.tagDepartment
                }
            })
            .disposed(by: disposeBag)

        // Chapters output
        viewModel.chapters
            .drive(onNext: { [weak self] chapters in
                self?.chapters = chapters
                self?.rebuildChapterList()
            })
            .disposed(by: disposeBag)

        // Saving state
        viewModel.isSaving
            .drive(activityIndicator.rx.isAnimating)
            .disposed(by: disposeBag)

        viewModel.isSaving
            .drive(onNext: { [weak self] saving in
                self?.saveButton.isEnabled        = !saving
                self?.view.isUserInteractionEnabled = !saving
                UIView.animate(withDuration: 0.2) {
                    self?.saveButton.alpha = saving ? 0.6 : 1.0
                }
            })
            .disposed(by: disposeBag)

        // Success
        viewModel.saveSuccess
            .observe(on: MainScheduler.instance)
            .subscribe(onNext: { [weak self] _ in
                let alert = UIAlertController(title: "Saved",
                                             message: "Course saved successfully.",
                                             preferredStyle: .alert)
                alert.addAction(UIAlertAction(title: "OK", style: .default))
                self?.present(alert, animated: true)
            })
            .disposed(by: disposeBag)

        // Error
        viewModel.saveError
            .observe(on: MainScheduler.instance)
            .subscribe(onNext: { [weak self] message in
                let alert = UIAlertController(title: "Save Failed", message: message, preferredStyle: .alert)
                alert.addAction(UIAlertAction(title: "OK", style: .default))
                self?.present(alert, animated: true)
            })
            .disposed(by: disposeBag)
    }

    // MARK: - Helpers

    private func currentCourseId() -> String? {
        // Retrieve from viewModel.course
        var courseId: String?
        viewModel.course.asObservable()
            .take(1)
            .subscribe(onNext: { courseId = $0?.id })
            .disposed(by: DisposeBag())
        return courseId
    }

    private func updateRoleCheckboxes() {
        for (i, btn) in roleCheckboxes.enumerated() {
            let role = CourseEditorViewController.allRoles[i]
            btn.isSelected = selectedRoles.contains(role)
        }
    }
}

// MARK: - UITextViewDelegate

extension CourseEditorViewController: UITextViewDelegate {
    func textViewDidChange(_ textView: UITextView) {
        descriptionPlaceholder.isHidden = !textView.text.isEmpty
    }

    func textViewDidBeginEditing(_ textView: UITextView) {
        descriptionPlaceholder.isHidden = true
    }

    func textViewDidEndEditing(_ textView: UITextView) {
        descriptionPlaceholder.isHidden = !textView.text.isEmpty
    }
}
