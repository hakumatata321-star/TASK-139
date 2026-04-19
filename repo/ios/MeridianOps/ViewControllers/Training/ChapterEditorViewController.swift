import UIKit
import Foundation
import RealmSwift

// MARK: - ChapterEditorViewController

final class ChapterEditorViewController: UIViewController {

    // MARK: - Coordinator Callbacks

    var onAddResourceTapped: ((String, String) -> Void)?

    // MARK: - Private State

    private let courseId: String
    private let chapterId: String?
    private var resolvedChapterId: String?

    // When editing an existing chapter, we hold a live reference to the
    // EmbeddedObject inside the parent Course so we can read its current
    // resources list and persist mutations through the parent.
    private var existingChapter: Chapter? {
        guard let chapId = chapterId,
              let course = RealmManager.shared.realm
                .objects(Course.self)
                .filter("id == %@", courseId).first
        else { return nil }
        return course.chapters.first(where: { $0.id == chapId })
    }

    // MARK: - UI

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

    // Title field
    private let titleLabel: UILabel = {
        let lbl = UILabel()
        lbl.translatesAutoresizingMaskIntoConstraints = false
        lbl.text      = "Chapter Title"
        lbl.font      = UIFont.systemFont(ofSize: 14, weight: .semibold)
        lbl.textColor = .secondaryLabel
        return lbl
    }()

    private let titleField: UITextField = {
        let tf = UITextField()
        tf.translatesAutoresizingMaskIntoConstraints = false
        tf.placeholder   = "Enter chapter title"
        tf.borderStyle   = .roundedRect
        tf.font          = UIFont.preferredFont(forTextStyle: .body)
        tf.adjustsFontForContentSizeCategory = true
        tf.returnKeyType = .done
        tf.clearButtonMode = .whileEditing
        tf.heightAnchor.constraint(greaterThanOrEqualToConstant: 44).isActive = true
        return tf
    }()

    // Order stepper row
    private let orderLabel: UILabel = {
        let lbl = UILabel()
        lbl.translatesAutoresizingMaskIntoConstraints = false
        lbl.text      = "Order"
        lbl.font      = UIFont.systemFont(ofSize: 14, weight: .semibold)
        lbl.textColor = .secondaryLabel
        return lbl
    }()

    private let orderValueLabel: UILabel = {
        let lbl = UILabel()
        lbl.translatesAutoresizingMaskIntoConstraints = false
        lbl.text      = "1"
        lbl.font      = UIFont.preferredFont(forTextStyle: .body)
        lbl.textColor = .label
        lbl.textAlignment = .center
        lbl.widthAnchor.constraint(greaterThanOrEqualToConstant: 40).isActive = true
        return lbl
    }()

    private let orderStepper: UIStepper = {
        let s = UIStepper()
        s.translatesAutoresizingMaskIntoConstraints = false
        s.minimumValue = 1
        s.maximumValue = 999
        s.stepValue    = 1
        s.value        = 1
        return s
    }()

    // Resources section
    private let resourcesSectionLabel: UILabel = {
        let lbl = UILabel()
        lbl.translatesAutoresizingMaskIntoConstraints = false
        lbl.text      = "Resources"
        lbl.font      = UIFont.systemFont(ofSize: 18, weight: .semibold)
        lbl.textColor = .label
        return lbl
    }()

    private let resourcesTableView: UITableView = {
        let tv = UITableView(frame: .zero, style: .insetGrouped)
        tv.translatesAutoresizingMaskIntoConstraints = false
        tv.isScrollEnabled    = false
        tv.estimatedRowHeight = 50
        tv.rowHeight          = UITableView.automaticDimension
        tv.backgroundColor    = .clear
        tv.register(UITableViewCell.self, forCellReuseIdentifier: "ResourceRow")
        return tv
    }()

    private let emptyResourcesLabel: UILabel = {
        let lbl = UILabel()
        lbl.translatesAutoresizingMaskIntoConstraints = false
        lbl.text          = "No resources yet. Save the chapter first, then tap \"Add Resource\"."
        lbl.font          = UIFont.preferredFont(forTextStyle: .callout)
        lbl.textColor     = .tertiaryLabel
        lbl.numberOfLines = 0
        lbl.textAlignment = .center
        return lbl
    }()

    private let activityIndicator: UIActivityIndicatorView = {
        let ai = UIActivityIndicatorView(style: .medium)
        ai.translatesAutoresizingMaskIntoConstraints = false
        ai.hidesWhenStopped = true
        return ai
    }()

    // Snapshot of resources for the table
    private var resources: [Resource] = []

    // MARK: - Init

    init(courseId: String, chapterId: String?) {
        self.courseId  = courseId
        self.chapterId = chapterId
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) not supported") }

    // MARK: - Lifecycle

    override func loadView() {
        super.loadView()
        view.backgroundColor = .systemGroupedBackground
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        navigationItem.largeTitleDisplayMode = .never
        setupNavigationBar()
        setupUI()
        setupConstraints()
        setupKeyboardDismiss()
        populateExistingChapter()
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        // Refresh resources in case the user just added one and came back
        reloadResources()
    }

    // MARK: - Navigation Bar

    private func setupNavigationBar() {
        navigationItem.rightBarButtonItems = [
            UIBarButtonItem(title: "Save",
                            style: .done,
                            target: self,
                            action: #selector(saveTapped)),
            UIBarButtonItem(title: "Add Resource",
                            style: .plain,
                            target: self,
                            action: #selector(addResourceTapped))
        ]
    }

    // MARK: - Setup

    private func setupUI() {
        resourcesTableView.dataSource = self
        resourcesTableView.delegate   = self

        // Order stepper row
        let stepperRow = UIStackView(arrangedSubviews: [orderLabel, orderValueLabel, orderStepper])
        stepperRow.translatesAutoresizingMaskIntoConstraints = false
        stepperRow.axis      = .horizontal
        stepperRow.alignment = .center
        stepperRow.spacing   = 12

        orderStepper.addTarget(self, action: #selector(stepperChanged), for: .valueChanged)

        // Resources header row
        let resourcesHeader = UIStackView(arrangedSubviews: [resourcesSectionLabel])
        resourcesHeader.translatesAutoresizingMaskIntoConstraints = false
        resourcesHeader.axis = .horizontal

        [
            titleLabel,
            titleField,
            makeDivider(),
            stepperRow,
            makeDivider(),
            resourcesHeader,
            emptyResourcesLabel,
            resourcesTableView,
            activityIndicator
        ].forEach { formStack.addArrangedSubview($0) }

        contentView.addSubview(formStack)
        scrollView.addSubview(contentView)
        view.addSubview(scrollView)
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

    // MARK: - Populate Existing

    private func populateExistingChapter() {
        guard let chapter = existingChapter else { return }
        titleField.text        = chapter.title
        orderStepper.value     = Double(chapter.position > 0 ? chapter.position : 1)
        orderValueLabel.text   = "\(Int(orderStepper.value))"
        resolvedChapterId      = chapter.id
        reloadResources()
    }

    private func reloadResources() {
        guard let chapter = existingChapter else {
            resources = []
            updateResourcesVisibility()
            return
        }
        // Take a frozen snapshot so the table can use it safely off the live List
        resources = Array(chapter.resources)
        updateResourcesVisibility()
        updateTableHeight()
        resourcesTableView.reloadData()
    }

    private func updateResourcesVisibility() {
        let hasResources = !resources.isEmpty
        emptyResourcesLabel.isHidden  = hasResources || resolvedChapterId == nil
        // Show a hint before first save
        if resolvedChapterId == nil {
            emptyResourcesLabel.isHidden = false
        }
        resourcesTableView.isHidden = !hasResources
    }

    private func updateTableHeight() {
        resourcesTableView.layoutIfNeeded()
        let height = resourcesTableView.contentSize.height
        resourcesTableView.constraints
            .filter { $0.firstAttribute == .height }
            .forEach { $0.isActive = false }
        if height > 0 {
            resourcesTableView.heightAnchor
                .constraint(equalToConstant: height).isActive = true
        }
    }

    // MARK: - Actions

    @objc private func stepperChanged() {
        orderValueLabel.text = "\(Int(orderStepper.value))"
    }

    @objc private func saveTapped() {
        let title = titleField.text?.trimmingCharacters(in: .whitespaces) ?? ""
        guard !title.isEmpty else {
            showAlert(title: "Validation", message: "Chapter title is required.")
            return
        }

        activityIndicator.startAnimating()
        navigationItem.rightBarButtonItems?.forEach { $0.isEnabled = false }

        do {
            if let existingId = chapterId {
                // Update existing chapter
                try CourseRepository.shared.updateChapter(
                    courseId: courseId,
                    chapterId: existingId,
                    title: title
                )
                resolvedChapterId = existingId
            } else {
                // Create new chapter; position is 1-based from stepper
                let position = Int(orderStepper.value) - 1
                let newId = try CourseRepository.shared.addChapter(
                    to: courseId,
                    title: title,
                    position: position
                )
                resolvedChapterId = newId
            }
            reloadResources()
            showAlert(title: "Saved", message: "Chapter saved successfully.")
        } catch {
            showAlert(title: "Save Failed", message: error.localizedDescription)
        }

        activityIndicator.stopAnimating()
        navigationItem.rightBarButtonItems?.forEach { $0.isEnabled = true }
    }

    @objc private func addResourceTapped() {
        guard let chapId = resolvedChapterId ?? chapterId else {
            // Prompt user to save first
            let alert = UIAlertController(
                title: "Save First",
                message: "Please save the chapter before adding resources.",
                preferredStyle: .alert
            )
            alert.addAction(UIAlertAction(title: "Save Now", style: .default) { [weak self] _ in
                self?.saveTapped()
            })
            alert.addAction(UIAlertAction(title: "Cancel", style: .cancel))
            present(alert, animated: true)
            return
        }
        onAddResourceTapped?(courseId, chapId)
    }

    // MARK: - Helpers

    private func makeDivider() -> UIView {
        let v = UIView()
        v.translatesAutoresizingMaskIntoConstraints = false
        v.backgroundColor = .separator
        v.heightAnchor.constraint(equalToConstant: 0.5).isActive = true
        return v
    }

    private func showAlert(title: String, message: String) {
        let alert = UIAlertController(title: title, message: message, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "OK", style: .default))
        present(alert, animated: true)
    }

    private func setupKeyboardDismiss() {
        let tap = UITapGestureRecognizer(target: view, action: #selector(UIView.endEditing(_:)))
        tap.cancelsTouchesInView = false
        view.addGestureRecognizer(tap)
    }
}

// MARK: - UITableViewDataSource / Delegate

extension ChapterEditorViewController: UITableViewDataSource, UITableViewDelegate {

    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        resources.count
    }

    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: "ResourceRow", for: indexPath)
        let resource = resources[indexPath.row]

        var config = cell.defaultContentConfiguration()
        config.text             = resource.title
        config.secondaryText    = resource.type.rawValue.uppercased()

        let symbolName: String
        switch resource.type {
        case .pdf:  symbolName = "doc.fill"
        case .docx: symbolName = "doc.richtext"
        case .mp4:  symbolName = "play.rectangle.fill"
        case .url:  symbolName = "link"
        }
        config.image = UIImage(systemName: symbolName)
        cell.contentConfiguration = config
        cell.selectionStyle = .none
        return cell
    }

    func tableView(_ tableView: UITableView, titleForHeaderInSection section: Int) -> String? {
        resources.isEmpty ? nil : "\(resources.count) resource\(resources.count == 1 ? "" : "s")"
    }
}
