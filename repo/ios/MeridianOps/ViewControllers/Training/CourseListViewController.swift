import UIKit
import RxSwift
import RxCocoa

final class CourseListViewController: UIViewController {

    // MARK: - ViewModel

    private let viewModel: CourseListViewModel

    // MARK: - Coordinator Callbacks

    var onCourseSelected: ((String) -> Void)?
    var onAddTapped: (() -> Void)?

    // MARK: - Dispose Bag

    private let disposeBag = DisposeBag()

    // MARK: - Data Source

    private var courses: [Course] = [] {
        didSet { applySnapshot() }
    }

    // MARK: - Diffable Data Source

    private typealias DataSource   = UICollectionViewDiffableDataSource<Section, CourseItem>
    private typealias Snapshot     = NSDiffableDataSourceSnapshot<Section, CourseItem>
    private typealias CellRegistration = UICollectionView.CellRegistration<CourseCell, CourseItem>

    private enum Section { case main }

    struct CourseItem: Hashable {
        let id: String
        let title: String
        let status: CourseStatus
        let authorId: String
        let coverImagePath: String
    }

    private var diffableDataSource: DataSource!

    // MARK: - UI Elements

    private let searchBar: UISearchBar = {
        let sb = UISearchBar()
        sb.translatesAutoresizingMaskIntoConstraints = false
        sb.placeholder        = "Search courses…"
        sb.searchBarStyle     = .minimal
        sb.accessibilityLabel = "Search courses"
        return sb
    }()

    private let statusFilter: UISegmentedControl = {
        let sc = UISegmentedControl(items: ["All", "Draft", "Published", "Archived"])
        sc.translatesAutoresizingMaskIntoConstraints = false
        sc.selectedSegmentIndex = 0
        return sc
    }()

    private let tagFilterButton: UIButton = {
        var config        = UIButton.Configuration.tinted()
        config.title      = "Tags"
        config.image      = UIImage(systemName: "tag")
        config.imagePlacement = .leading
        config.cornerStyle    = .medium
        let btn           = UIButton(configuration: config)
        btn.translatesAutoresizingMaskIntoConstraints = false
        btn.accessibilityLabel = "Filter by tags"
        return btn
    }()

    private lazy var collectionView: UICollectionView = {
        let cv = UICollectionView(frame: .zero, collectionViewLayout: makeLayout())
        cv.translatesAutoresizingMaskIntoConstraints = false
        cv.backgroundColor      = .systemGroupedBackground
        cv.alwaysBounceVertical = true
        cv.keyboardDismissMode  = .onDrag
        return cv
    }()

    private let emptyStateView: UIView = {
        let v = UIView()
        v.translatesAutoresizingMaskIntoConstraints = false
        v.isHidden = true

        let imageView = UIImageView(image: UIImage(systemName: "tray.fill"))
        imageView.translatesAutoresizingMaskIntoConstraints = false
        imageView.tintColor    = .tertiaryLabel
        imageView.contentMode  = .scaleAspectFit

        let label = UILabel()
        label.translatesAutoresizingMaskIntoConstraints = false
        label.text                              = "No courses found"
        label.font                              = UIFont.preferredFont(forTextStyle: .title3)
        label.adjustsFontForContentSizeCategory = true
        label.textColor                         = .secondaryLabel
        label.textAlignment                     = .center

        let sub = UILabel()
        sub.translatesAutoresizingMaskIntoConstraints = false
        sub.text                              = "Try adjusting your search or filters."
        sub.font                              = UIFont.preferredFont(forTextStyle: .body)
        sub.adjustsFontForContentSizeCategory = true
        sub.textColor                         = .tertiaryLabel
        sub.textAlignment                     = .center
        sub.numberOfLines                     = 2

        let stack = UIStackView(arrangedSubviews: [imageView, label, sub])
        stack.translatesAutoresizingMaskIntoConstraints = false
        stack.axis      = .vertical
        stack.alignment = .center
        stack.spacing   = 12

        v.addSubview(stack)
        NSLayoutConstraint.activate([
            imageView.widthAnchor.constraint(equalToConstant: 64),
            imageView.heightAnchor.constraint(equalToConstant: 64),
            stack.centerXAnchor.constraint(equalTo: v.centerXAnchor),
            stack.centerYAnchor.constraint(equalTo: v.centerYAnchor),
            stack.leadingAnchor.constraint(greaterThanOrEqualTo: v.leadingAnchor, constant: 24),
            stack.trailingAnchor.constraint(lessThanOrEqualTo: v.trailingAnchor, constant: -24)
        ])
        return v
    }()

    private let fabButton: UIButton = {
        var config                    = UIButton.Configuration.filled()
        config.image                  = UIImage(systemName: "plus")
        config.cornerStyle            = .capsule
        config.baseBackgroundColor    = UIColor(named: "AccentColor") ?? .systemBlue
        config.contentInsets          = NSDirectionalEdgeInsets(top: 16, leading: 16, bottom: 16, trailing: 16)
        let btn                       = UIButton(configuration: config)
        btn.translatesAutoresizingMaskIntoConstraints = false
        btn.layer.shadowColor         = UIColor.black.cgColor
        btn.layer.shadowOpacity       = 0.25
        btn.layer.shadowRadius        = 6
        btn.layer.shadowOffset        = CGSize(width: 0, height: 3)
        btn.accessibilityLabel        = "Add course"
        return btn
    }()

    private let activityIndicator: UIActivityIndicatorView = {
        let ai = UIActivityIndicatorView(style: .large)
        ai.translatesAutoresizingMaskIntoConstraints = false
        ai.hidesWhenStopped = true
        return ai
    }()

    // MARK: - Init

    init(viewModel: CourseListViewModel) {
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
        configureDiffableDataSource()
        bindViewModel()
    }

    override func viewWillTransition(to size: CGSize, with coordinator: UIViewControllerTransitionCoordinator) {
        super.viewWillTransition(to: size, with: coordinator)
        coordinator.animate { _ in
            self.collectionView.collectionViewLayout.invalidateLayout()
        }
    }

    // MARK: - Layout

    private func makeLayout() -> UICollectionViewCompositionalLayout {
        UICollectionViewCompositionalLayout { [weak self] _, env in
            let availableWidth  = env.container.effectiveContentSize.width
            let isIpad          = UIDevice.current.userInterfaceIdiom == .pad
            let columnCount     = availableWidth > 600 ? (isIpad ? 3 : 2) : 2
            let spacing: CGFloat = 12
            let totalSpacing    = spacing * CGFloat(columnCount - 1) + spacing * 2
            let itemWidth       = (availableWidth - totalSpacing) / CGFloat(columnCount)

            let itemSize    = NSCollectionLayoutSize(widthDimension: .absolute(itemWidth),
                                                    heightDimension: .estimated(220))
            let item        = NSCollectionLayoutItem(layoutSize: itemSize)

            let groupSize   = NSCollectionLayoutSize(widthDimension: .fractionalWidth(1.0),
                                                    heightDimension: .estimated(220))
            let group       = NSCollectionLayoutGroup.horizontal(layoutSize: groupSize, subitems: Array(repeating: item, count: columnCount))
            group.interItemSpacing = .fixed(spacing)

            let section = NSCollectionLayoutSection(group: group)
            section.contentInsets       = NSDirectionalEdgeInsets(top: spacing, leading: spacing, bottom: spacing, trailing: spacing)
            section.interGroupSpacing   = spacing
            return section
        }
    }

    // MARK: - Diffable Data Source

    private func configureDiffableDataSource() {
        let cellReg = CellRegistration { cell, _, item in
            cell.configure(with: item)
        }

        diffableDataSource = DataSource(collectionView: collectionView) { cv, indexPath, item in
            cv.dequeueConfiguredReusableCell(using: cellReg, for: indexPath, item: item)
        }
    }

    private func applySnapshot() {
        var snapshot = Snapshot()
        snapshot.appendSections([.main])
        let items = courses.map { CourseItem(
            id: $0.id,
            title: $0.title,
            status: $0.status,
            authorId: $0.authorId,
            coverImagePath: $0.coverImagePath
        )}
        snapshot.appendItems(items, toSection: .main)
        diffableDataSource.apply(snapshot, animatingDifferences: true)
        emptyStateView.isHidden = !courses.isEmpty
    }

    // MARK: - Setup

    private func setupUI() {
        let filterRow = UIStackView(arrangedSubviews: [statusFilter, tagFilterButton])
        filterRow.translatesAutoresizingMaskIntoConstraints = false
        filterRow.axis    = .horizontal
        filterRow.spacing = 12
        filterRow.alignment = .center

        view.addSubview(searchBar)
        view.addSubview(filterRow)
        view.addSubview(collectionView)
        view.addSubview(emptyStateView)
        view.addSubview(fabButton)
        view.addSubview(activityIndicator)

        collectionView.delegate = self
        // Refresh control
        let refresh = UIRefreshControl()
        refresh.rx.controlEvent(.valueChanged)
            .bind(to: viewModel.refreshTrigger)
            .disposed(by: disposeBag)
        viewModel.isLoading
            .drive(onNext: { [weak refresh] loading in
                if !loading { refresh?.endRefreshing() }
            })
            .disposed(by: disposeBag)
        collectionView.refreshControl = refresh

        // Store filterRow for constraints
        filterRow.tag = 999
        view.addSubview(filterRow) // Will be layout-constrained below
    }

    private func setupConstraints() {
        let guide   = view.safeAreaLayoutGuide
        let filterRow = view.viewWithTag(999) as? UIStackView

        NSLayoutConstraint.activate([
            searchBar.topAnchor.constraint(equalTo: guide.topAnchor),
            searchBar.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            searchBar.trailingAnchor.constraint(equalTo: view.trailingAnchor)
        ])

        if let fr = filterRow {
            NSLayoutConstraint.activate([
                fr.topAnchor.constraint(equalTo: searchBar.bottomAnchor, constant: 8),
                fr.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 16),
                fr.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -16),

                collectionView.topAnchor.constraint(equalTo: fr.bottomAnchor, constant: 8),
                collectionView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
                collectionView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
                collectionView.bottomAnchor.constraint(equalTo: guide.bottomAnchor)
            ])
        }

        NSLayoutConstraint.activate([
            emptyStateView.topAnchor.constraint(equalTo: collectionView.topAnchor),
            emptyStateView.leadingAnchor.constraint(equalTo: collectionView.leadingAnchor),
            emptyStateView.trailingAnchor.constraint(equalTo: collectionView.trailingAnchor),
            emptyStateView.bottomAnchor.constraint(equalTo: collectionView.bottomAnchor),

            fabButton.trailingAnchor.constraint(equalTo: guide.trailingAnchor, constant: -20),
            fabButton.bottomAnchor.constraint(equalTo: guide.bottomAnchor, constant: -20),
            fabButton.widthAnchor.constraint(equalToConstant: 56),
            fabButton.heightAnchor.constraint(equalToConstant: 56),

            activityIndicator.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            activityIndicator.centerYAnchor.constraint(equalTo: view.centerYAnchor)
        ])
    }

    // MARK: - ViewModel Binding

    private func bindViewModel() {
        // Search text
        searchBar.rx.text.orEmpty
            .debounce(.milliseconds(300), scheduler: MainScheduler.instance)
            .bind(to: viewModel.searchText)
            .disposed(by: disposeBag)

        // Status filter
        statusFilter.rx.selectedSegmentIndex
            .map { index -> CourseStatus? in
                switch index {
                case 1: return .draft
                case 2: return .published
                case 3: return .archived
                default: return nil
                }
            }
            .bind(to: viewModel.statusFilter)
            .disposed(by: disposeBag)

        // FAB
        fabButton.rx.tap
            .subscribe(onNext: { [weak self] in self?.onAddTapped?() })
            .disposed(by: disposeBag)

        // Tag filter
        tagFilterButton.rx.tap
            .subscribe(onNext: { [weak self] in self?.showTagFilterSheet() })
            .disposed(by: disposeBag)

        // Courses output
        viewModel.courses
            .drive(onNext: { [weak self] courses in
                self?.courses = courses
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

    // MARK: - Tag Filter Sheet

    private func showTagFilterSheet() {
        let alert = UIAlertController(title: "Filter by Tags",
                                      message: "Tag filtering coming soon.",
                                      preferredStyle: .actionSheet)
        alert.addAction(UIAlertAction(title: "Cancel", style: .cancel))
        if let popover = alert.popoverPresentationController {
            popover.sourceView = tagFilterButton
            popover.sourceRect = tagFilterButton.bounds
        }
        present(alert, animated: true)
    }
}

// MARK: - UICollectionViewDelegate

extension CourseListViewController: UICollectionViewDelegate {
    func collectionView(_ collectionView: UICollectionView, didSelectItemAt indexPath: IndexPath) {
        collectionView.deselectItem(at: indexPath, animated: true)
        guard let item = diffableDataSource.itemIdentifier(for: indexPath) else { return }
        onCourseSelected?(item.id)
    }
}

// MARK: - CourseCell

private final class CourseCell: UICollectionViewCell {

    private let thumbnailView: UIImageView = {
        let iv = UIImageView()
        iv.translatesAutoresizingMaskIntoConstraints = false
        iv.contentMode   = .scaleAspectFill
        iv.clipsToBounds = true
        iv.backgroundColor = .systemGray5
        iv.image = UIImage(systemName: "photo.fill")
        iv.tintColor = .systemGray3
        return iv
    }()

    private let statusBadge: UILabel = {
        let lbl = UILabel()
        lbl.translatesAutoresizingMaskIntoConstraints = false
        lbl.font                              = UIFont.systemFont(ofSize: 10, weight: .semibold)
        lbl.adjustsFontForContentSizeCategory = true
        lbl.textColor                         = .white
        lbl.textAlignment                     = .center
        lbl.layer.cornerRadius                = 4
        lbl.layer.masksToBounds               = true
        lbl.contentMode                       = .center
        return lbl
    }()

    private let titleLabel: UILabel = {
        let lbl = UILabel()
        lbl.translatesAutoresizingMaskIntoConstraints = false
        lbl.font                              = UIFont.preferredFont(forTextStyle: .callout)
        lbl.adjustsFontForContentSizeCategory = true
        lbl.textColor                         = .label
        lbl.numberOfLines                     = 2
        return lbl
    }()

    private let authorLabel: UILabel = {
        let lbl = UILabel()
        lbl.translatesAutoresizingMaskIntoConstraints = false
        lbl.font                              = UIFont.preferredFont(forTextStyle: .caption2)
        lbl.adjustsFontForContentSizeCategory = true
        lbl.textColor                         = .secondaryLabel
        lbl.numberOfLines                     = 1
        return lbl
    }()

    override init(frame: CGRect) {
        super.init(frame: frame)
        contentView.backgroundColor     = .secondarySystemGroupedBackground
        contentView.layer.cornerRadius  = 10
        contentView.layer.masksToBounds = true
        contentView.addSubview(thumbnailView)
        contentView.addSubview(statusBadge)
        contentView.addSubview(titleLabel)
        contentView.addSubview(authorLabel)

        NSLayoutConstraint.activate([
            thumbnailView.topAnchor.constraint(equalTo: contentView.topAnchor),
            thumbnailView.leadingAnchor.constraint(equalTo: contentView.leadingAnchor),
            thumbnailView.trailingAnchor.constraint(equalTo: contentView.trailingAnchor),
            thumbnailView.heightAnchor.constraint(equalTo: contentView.widthAnchor, multiplier: 0.6),

            statusBadge.topAnchor.constraint(equalTo: thumbnailView.topAnchor, constant: 8),
            statusBadge.trailingAnchor.constraint(equalTo: thumbnailView.trailingAnchor, constant: -8),
            statusBadge.heightAnchor.constraint(equalToConstant: 18),
            statusBadge.widthAnchor.constraint(greaterThanOrEqualToConstant: 50),

            titleLabel.topAnchor.constraint(equalTo: thumbnailView.bottomAnchor, constant: 8),
            titleLabel.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 8),
            titleLabel.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -8),

            authorLabel.topAnchor.constraint(equalTo: titleLabel.bottomAnchor, constant: 4),
            authorLabel.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 8),
            authorLabel.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -8),
            authorLabel.bottomAnchor.constraint(equalTo: contentView.bottomAnchor, constant: -8)
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) not supported") }

    typealias CourseListItem = CourseListViewController.CourseItem

    func configure(with item: CourseListItem) {
        titleLabel.text  = item.title
        authorLabel.text = "Author: \(item.authorId)"

        switch item.status {
        case .draft:
            statusBadge.text            = " Draft "
            statusBadge.backgroundColor = .systemOrange
        case .published:
            statusBadge.text            = " Published "
            statusBadge.backgroundColor = .systemGreen
        case .archived:
            statusBadge.text            = " Archived "
            statusBadge.backgroundColor = .systemGray
        }

        if !item.coverImagePath.isEmpty,
           let image = UIImage(contentsOfFile: item.coverImagePath) {
            thumbnailView.image    = image
            thumbnailView.tintColor = nil
        } else {
            thumbnailView.image     = UIImage(systemName: "photo.fill")
            thumbnailView.tintColor = .systemGray3
        }
    }
}
