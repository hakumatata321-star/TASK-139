import UIKit
import RxSwift
import RxCocoa

final class CourseDetailViewController: UIViewController {

    // MARK: - ViewModel

    private let viewModel: CourseDetailViewModel

    // MARK: - Dispose Bag

    private let disposeBag = DisposeBag()

    // MARK: - State

    private var chapters: [Chapter] = []
    private var expandedChapterIds: Set<String> = []
    private var currentCourse: Course?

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

    // Header card
    private let headerCard: UIView = {
        let v = UIView()
        v.translatesAutoresizingMaskIntoConstraints = false
        v.backgroundColor     = .secondarySystemGroupedBackground
        v.layer.cornerRadius  = 12
        v.layer.masksToBounds = true
        return v
    }()

    private let courseTitleLabel: UILabel = {
        let lbl = UILabel()
        lbl.translatesAutoresizingMaskIntoConstraints = false
        lbl.font                              = UIFont.systemFont(ofSize: 22, weight: .bold)
        lbl.adjustsFontForContentSizeCategory = true
        lbl.textColor                         = .label
        lbl.numberOfLines                     = 0
        lbl.accessibilityTraits               = .header
        return lbl
    }()

    private let statusBadge: UILabel = {
        let lbl = UILabel()
        lbl.translatesAutoresizingMaskIntoConstraints = false
        lbl.font                              = UIFont.systemFont(ofSize: 11, weight: .semibold)
        lbl.adjustsFontForContentSizeCategory = true
        lbl.textColor                         = .white
        lbl.textAlignment                     = .center
        lbl.layer.cornerRadius                = 5
        lbl.layer.masksToBounds               = true
        return lbl
    }()

    private let descriptionLabel: UILabel = {
        let lbl = UILabel()
        lbl.translatesAutoresizingMaskIntoConstraints = false
        lbl.font                              = UIFont.preferredFont(forTextStyle: .body)
        lbl.adjustsFontForContentSizeCategory = true
        lbl.textColor                         = .secondaryLabel
        lbl.numberOfLines                     = 0
        return lbl
    }()

    private let metaLabel: UILabel = {
        let lbl = UILabel()
        lbl.translatesAutoresizingMaskIntoConstraints = false
        lbl.font                              = UIFont.preferredFont(forTextStyle: .caption1)
        lbl.adjustsFontForContentSizeCategory = true
        lbl.textColor                         = .tertiaryLabel
        lbl.numberOfLines                     = 0
        return lbl
    }()

    // Action buttons
    private let publishButton: UIButton = {
        var config                    = UIButton.Configuration.filled()
        config.title                  = "Publish"
        config.image                  = UIImage(systemName: "checkmark.seal")
        config.imagePlacement         = .leading
        config.cornerStyle            = .medium
        config.baseBackgroundColor    = .systemGreen
        let btn                       = UIButton(configuration: config)
        btn.translatesAutoresizingMaskIntoConstraints = false
        btn.isHidden                  = true
        btn.heightAnchor.constraint(greaterThanOrEqualToConstant: 44).isActive = true
        return btn
    }()

    private let archiveButton: UIButton = {
        var config                    = UIButton.Configuration.tinted()
        config.title                  = "Archive"
        config.image                  = UIImage(systemName: "archivebox")
        config.imagePlacement         = .leading
        config.cornerStyle            = .medium
        config.baseBackgroundColor    = .systemGray
        let btn                       = UIButton(configuration: config)
        btn.translatesAutoresizingMaskIntoConstraints = false
        btn.isHidden                  = true
        btn.heightAnchor.constraint(greaterThanOrEqualToConstant: 44).isActive = true
        return btn
    }()

    // Chapters table
    private let chaptersSectionLabel: UILabel = {
        let lbl = UILabel()
        lbl.translatesAutoresizingMaskIntoConstraints = false
        lbl.text                              = "Chapters"
        lbl.font                              = UIFont.systemFont(ofSize: 18, weight: .semibold)
        lbl.adjustsFontForContentSizeCategory = true
        lbl.textColor                         = .label
        return lbl
    }()

    private let tableView: UITableView = {
        let tv = UITableView(frame: .zero, style: .insetGrouped)
        tv.translatesAutoresizingMaskIntoConstraints = false
        tv.isScrollEnabled          = false
        tv.estimatedRowHeight       = 60
        tv.rowHeight                = UITableView.automaticDimension
        tv.backgroundColor          = .clear
        tv.register(ChapterCell.self,   forCellReuseIdentifier: ChapterCell.reuseID)
        tv.register(ResourceCell.self,  forCellReuseIdentifier: ResourceCell.reuseID)
        return tv
    }()

    private let activityIndicator: UIActivityIndicatorView = {
        let ai = UIActivityIndicatorView(style: .large)
        ai.translatesAutoresizingMaskIntoConstraints = false
        ai.hidesWhenStopped = true
        return ai
    }()

    // MARK: - Init

    init(viewModel: CourseDetailViewModel) {
        self.viewModel = viewModel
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
        setupUI()
        setupConstraints()
        bindViewModel()
    }

    // MARK: - Setup

    private func setupUI() {
        tableView.dataSource = self
        tableView.delegate   = self

        let headerStack = UIStackView(arrangedSubviews: [courseTitleLabel, statusBadge])
        headerStack.translatesAutoresizingMaskIntoConstraints = false
        headerStack.axis      = .horizontal
        headerStack.alignment = .firstBaseline
        headerStack.spacing   = 12

        let actionStack = UIStackView(arrangedSubviews: [publishButton, archiveButton])
        actionStack.translatesAutoresizingMaskIntoConstraints = false
        actionStack.axis         = .horizontal
        actionStack.spacing      = 12
        actionStack.distribution = .fillEqually

        let cardStack = UIStackView(arrangedSubviews: [headerStack, descriptionLabel, metaLabel, actionStack])
        cardStack.translatesAutoresizingMaskIntoConstraints = false
        cardStack.axis    = .vertical
        cardStack.spacing = 12

        headerCard.addSubview(cardStack)
        NSLayoutConstraint.activate([
            cardStack.topAnchor.constraint(equalTo: headerCard.topAnchor, constant: 16),
            cardStack.leadingAnchor.constraint(equalTo: headerCard.leadingAnchor, constant: 16),
            cardStack.trailingAnchor.constraint(equalTo: headerCard.trailingAnchor, constant: -16),
            cardStack.bottomAnchor.constraint(equalTo: headerCard.bottomAnchor, constant: -16)
        ])

        let mainStack = UIStackView(arrangedSubviews: [headerCard, chaptersSectionLabel, tableView])
        mainStack.translatesAutoresizingMaskIntoConstraints = false
        mainStack.axis    = .vertical
        mainStack.spacing = 16

        contentView.addSubview(mainStack)
        NSLayoutConstraint.activate([
            mainStack.topAnchor.constraint(equalTo: contentView.topAnchor, constant: 16),
            mainStack.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 16),
            mainStack.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -16),
            mainStack.bottomAnchor.constraint(equalTo: contentView.bottomAnchor, constant: -24)
        ])

        scrollView.addSubview(contentView)
        view.addSubview(scrollView)
        view.addSubview(activityIndicator)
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

            activityIndicator.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            activityIndicator.centerYAnchor.constraint(equalTo: view.centerYAnchor)
        ])
    }

    // MARK: - Table Height Update

    private func updateTableHeight() {
        tableView.invalidateIntrinsicContentSize()
        tableView.setNeedsLayout()
        tableView.layoutIfNeeded()
        let height = tableView.contentSize.height
        tableView.constraints.filter { $0.firstAttribute == .height }.forEach { $0.isActive = false }
        tableView.heightAnchor.constraint(equalToConstant: max(height, 60)).isActive = true
    }

    // MARK: - ViewModel Binding

    private func bindViewModel() {
        // Course data
        viewModel.course
            .drive(onNext: { [weak self] course in
                guard let self = self, let course = course else { return }
                self.currentCourse = course
                self.title                    = course.title
                self.courseTitleLabel.text    = course.title
                self.descriptionLabel.text    = course.courseDescription

                let fmt = DateFormatter()
                fmt.dateStyle = .medium
                let updatedStr = fmt.string(from: course.updatedAt)
                let publishedStr = course.publishedAt.map { fmt.string(from: $0) } ?? "Not published"
                self.metaLabel.text = "Author: \(course.authorId)\nUpdated: \(updatedStr)\nPublished: \(publishedStr)"

                switch course.status {
                case .draft:
                    self.statusBadge.text            = " Draft "
                    self.statusBadge.backgroundColor = .systemOrange
                    self.publishButton.isHidden       = false
                    self.archiveButton.isHidden       = true
                case .published:
                    self.statusBadge.text            = " Published "
                    self.statusBadge.backgroundColor = .systemGreen
                    self.publishButton.isHidden       = true
                    self.archiveButton.isHidden       = false
                case .archived:
                    self.statusBadge.text            = " Archived "
                    self.statusBadge.backgroundColor = .systemGray
                    self.publishButton.isHidden       = true
                    self.archiveButton.isHidden       = true
                }
            })
            .disposed(by: disposeBag)

        // Chapters
        viewModel.chapters
            .drive(onNext: { [weak self] chapters in
                guard let self = self else { return }
                self.chapters = chapters
                self.tableView.reloadData()
                self.updateTableHeight()
            })
            .disposed(by: disposeBag)

        // Can edit
        viewModel.canEdit
            .drive(onNext: { [weak self] canEdit in
                guard let self = self else { return }
                if canEdit {
                    let editBtn = UIBarButtonItem(
                        barButtonSystemItem: .edit,
                        target: self,
                        action: #selector(self.editTapped)
                    )
                    self.navigationItem.rightBarButtonItem = editBtn
                } else {
                    self.navigationItem.rightBarButtonItem = nil
                }
            })
            .disposed(by: disposeBag)

        // Actions
        publishButton.rx.tap
            .bind(to: viewModel.publishTapped)
            .disposed(by: disposeBag)

        archiveButton.rx.tap
            .subscribe(onNext: { [weak self] in
                guard let self = self else { return }
                let alert = UIAlertController(
                    title: "Archive Course",
                    message: "This course will no longer be visible to learners. Continue?",
                    preferredStyle: .alert
                )
                alert.addAction(UIAlertAction(title: "Archive", style: .destructive) { [weak self] _ in
                    self?.viewModel.archiveTapped.onNext(())
                })
                alert.addAction(UIAlertAction(title: "Cancel", style: .cancel))
                self.present(alert, animated: true)
            })
            .disposed(by: disposeBag)

        // Action success
        viewModel.actionSuccess
            .observe(on: MainScheduler.instance)
            .subscribe(onNext: { [weak self] course in
                let status = course.status.rawValue.capitalized
                let alert  = UIAlertController(title: "Success",
                                               message: "Course is now \(status).",
                                               preferredStyle: .alert)
                alert.addAction(UIAlertAction(title: "OK", style: .default))
                self?.present(alert, animated: true)
            })
            .disposed(by: disposeBag)

        // Loading
        viewModel.isLoading
            .drive(activityIndicator.rx.isAnimating)
            .disposed(by: disposeBag)

        // Error
        viewModel.error
            .observe(on: MainScheduler.instance)
            .subscribe(onNext: { [weak self] message in
                let alert = UIAlertController(title: "Error", message: message, preferredStyle: .alert)
                alert.addAction(UIAlertAction(title: "OK", style: .default))
                self?.present(alert, animated: true)
            })
            .disposed(by: disposeBag)
    }

    @objc private func editTapped() {
        viewModel.editTapped.onNext(())
    }
}

// MARK: - UITableViewDataSource / Delegate

extension CourseDetailViewController: UITableViewDataSource, UITableViewDelegate {

    func numberOfSections(in tableView: UITableView) -> Int { chapters.count }

    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        let chapter = chapters[section]
        return expandedChapterIds.contains(chapter.id)
            ? chapter.resources.count + 1
            : 1
    }

    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let chapter = chapters[indexPath.section]

        if indexPath.row == 0 {
            let cell = tableView.dequeueReusableCell(withIdentifier: ChapterCell.reuseID, for: indexPath) as! ChapterCell
            let expanded = expandedChapterIds.contains(chapter.id)
            cell.configure(title: chapter.title,
                           resourceCount: chapter.resources.count,
                           isExpanded: expanded)
            return cell
        } else {
            let cell = tableView.dequeueReusableCell(withIdentifier: ResourceCell.reuseID, for: indexPath) as! ResourceCell
            let resource = chapter.resources[indexPath.row - 1]
            cell.configure(resource: resource)
            return cell
        }
    }

    func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        let chapter = chapters[indexPath.section]

        if indexPath.row == 0 {
            if expandedChapterIds.contains(chapter.id) {
                expandedChapterIds.remove(chapter.id)
            } else {
                expandedChapterIds.insert(chapter.id)
            }
            tableView.reloadSections(IndexSet(integer: indexPath.section), with: .automatic)
            updateTableHeight()
        } else {
            let resource = chapter.resources[indexPath.row - 1]
            viewModel.resourceSelected.onNext(resource.id)
        }
    }
}

// MARK: - Cells

private final class ChapterCell: UITableViewCell {
    static let reuseID = "ChapterCell"

    private let titleLabel: UILabel = {
        let lbl = UILabel()
        lbl.translatesAutoresizingMaskIntoConstraints = false
        lbl.font      = UIFont.systemFont(ofSize: 15, weight: .semibold)
        lbl.textColor = .label
        lbl.numberOfLines = 0
        return lbl
    }()

    private let countLabel: UILabel = {
        let lbl = UILabel()
        lbl.translatesAutoresizingMaskIntoConstraints = false
        lbl.font      = UIFont.preferredFont(forTextStyle: .caption1)
        lbl.textColor = .secondaryLabel
        return lbl
    }()

    private let chevron: UIImageView = {
        let iv = UIImageView(image: UIImage(systemName: "chevron.right"))
        iv.translatesAutoresizingMaskIntoConstraints = false
        iv.tintColor    = .tertiaryLabel
        iv.contentMode  = .scaleAspectFit
        iv.widthAnchor.constraint(equalToConstant: 16).isActive  = true
        iv.heightAnchor.constraint(equalToConstant: 16).isActive = true
        return iv
    }()

    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: style, reuseIdentifier: reuseIdentifier)
        let textStack = UIStackView(arrangedSubviews: [titleLabel, countLabel])
        textStack.translatesAutoresizingMaskIntoConstraints = false
        textStack.axis    = .vertical
        textStack.spacing = 2

        let row = UIStackView(arrangedSubviews: [textStack, chevron])
        row.translatesAutoresizingMaskIntoConstraints = false
        row.axis      = .horizontal
        row.alignment = .center
        row.spacing   = 8

        contentView.addSubview(row)
        NSLayoutConstraint.activate([
            row.topAnchor.constraint(equalTo: contentView.topAnchor, constant: 12),
            row.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 16),
            row.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -16),
            row.bottomAnchor.constraint(equalTo: contentView.bottomAnchor, constant: -12)
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    func configure(title: String, resourceCount: Int, isExpanded: Bool) {
        titleLabel.text = title
        countLabel.text = "\(resourceCount) resource\(resourceCount == 1 ? "" : "s")"
        UIView.animate(withDuration: 0.2) {
            self.chevron.transform = isExpanded
                ? CGAffineTransform(rotationAngle: .pi / 2)
                : .identity
        }
    }
}

private final class ResourceCell: UITableViewCell {
    static let reuseID = "ResourceCell"

    private let typeIcon: UIImageView = {
        let iv = UIImageView()
        iv.translatesAutoresizingMaskIntoConstraints = false
        iv.contentMode = .scaleAspectFit
        iv.widthAnchor.constraint(equalToConstant: 24).isActive  = true
        iv.heightAnchor.constraint(equalToConstant: 24).isActive = true
        return iv
    }()

    private let titleLabel: UILabel = {
        let lbl = UILabel()
        lbl.translatesAutoresizingMaskIntoConstraints = false
        lbl.font      = UIFont.preferredFont(forTextStyle: .subheadline)
        lbl.textColor = .label
        lbl.numberOfLines = 2
        return lbl
    }()

    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: style, reuseIdentifier: reuseIdentifier)
        indentationLevel = 1

        let row = UIStackView(arrangedSubviews: [typeIcon, titleLabel])
        row.translatesAutoresizingMaskIntoConstraints = false
        row.axis      = .horizontal
        row.alignment = .center
        row.spacing   = 10

        contentView.addSubview(row)
        NSLayoutConstraint.activate([
            row.topAnchor.constraint(equalTo: contentView.topAnchor, constant: 10),
            row.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 32),
            row.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -16),
            row.bottomAnchor.constraint(equalTo: contentView.bottomAnchor, constant: -10)
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    func configure(resource: Resource) {
        titleLabel.text = resource.title

        let symbolName: String
        switch resource.type {
        case .pdf:  symbolName = "doc.fill"
        case .docx: symbolName = "doc.richtext"
        case .mp4:  symbolName = "play.rectangle.fill"
        case .url:  symbolName = "link"
        }
        typeIcon.image    = UIImage(systemName: symbolName)
        typeIcon.tintColor = .secondaryLabel
    }
}
