import UIKit
import RxSwift
import RxCocoa

final class ReviewQueueViewController: UIViewController {

    // MARK: - ViewModel

    private let viewModel: ReviewQueueViewModel

    // MARK: - Dispose Bag

    private let disposeBag = DisposeBag()

    // MARK: - Data

    private var reviews: [ClockIn] = [] {
        didSet { tableView.reloadData() }
    }

    // MARK: - UI Elements

    private let tableView: UITableView = {
        let tv = UITableView(frame: .zero, style: .insetGrouped)
        tv.translatesAutoresizingMaskIntoConstraints = false
        tv.estimatedRowHeight = 120
        tv.rowHeight          = UITableView.automaticDimension
        tv.backgroundColor    = .systemGroupedBackground
        tv.register(ReviewCell.self, forCellReuseIdentifier: ReviewCell.reuseID)
        return tv
    }()

    private let emptyStateLabel: UILabel = {
        let lbl = UILabel()
        lbl.translatesAutoresizingMaskIntoConstraints = false
        lbl.text                              = "No pending reviews"
        lbl.font                              = UIFont.preferredFont(forTextStyle: .title3)
        lbl.adjustsFontForContentSizeCategory = true
        lbl.textColor                         = .secondaryLabel
        lbl.textAlignment                     = .center
        lbl.isHidden                          = true
        return lbl
    }()

    private let activityIndicator: UIActivityIndicatorView = {
        let ai = UIActivityIndicatorView(style: .large)
        ai.translatesAutoresizingMaskIntoConstraints = false
        ai.hidesWhenStopped = true
        return ai
    }()

    // MARK: - Init

    init(viewModel: ReviewQueueViewModel) {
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
        setupNavigationBar()
        bindViewModel()
    }

    // MARK: - Setup

    private func setupNavigationBar() {
        let refresh = UIBarButtonItem(
            barButtonSystemItem: .refresh,
            target: self,
            action: #selector(refreshTapped)
        )
        navigationItem.rightBarButtonItem = refresh
    }

    @objc private func refreshTapped() {
        viewModel.refreshTrigger.onNext(())
    }

    private func setupUI() {
        tableView.dataSource = self
        tableView.delegate   = self

        let refresh = UIRefreshControl()
        refresh.rx.controlEvent(.valueChanged)
            .bind(to: viewModel.refreshTrigger)
            .disposed(by: disposeBag)
        tableView.refreshControl = refresh

        view.addSubview(tableView)
        view.addSubview(emptyStateLabel)
        view.addSubview(activityIndicator)
    }

    private func setupConstraints() {
        let guide = view.safeAreaLayoutGuide

        NSLayoutConstraint.activate([
            tableView.topAnchor.constraint(equalTo: guide.topAnchor),
            tableView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            tableView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            tableView.bottomAnchor.constraint(equalTo: guide.bottomAnchor),

            emptyStateLabel.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            emptyStateLabel.centerYAnchor.constraint(equalTo: view.centerYAnchor),
            emptyStateLabel.leadingAnchor.constraint(greaterThanOrEqualTo: view.leadingAnchor, constant: 24),
            emptyStateLabel.trailingAnchor.constraint(lessThanOrEqualTo: view.trailingAnchor, constant: -24),

            activityIndicator.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            activityIndicator.centerYAnchor.constraint(equalTo: view.centerYAnchor)
        ])
    }

    // MARK: - ViewModel Binding

    private func bindViewModel() {
        viewModel.pendingReviews
            .drive(onNext: { [weak self] reviews in
                guard let self = self else { return }
                self.reviews = reviews
                self.emptyStateLabel.isHidden = !reviews.isEmpty
                self.tableView.refreshControl?.endRefreshing()
            })
            .disposed(by: disposeBag)

        viewModel.isLoading
            .drive(activityIndicator.rx.isAnimating)
            .disposed(by: disposeBag)

        viewModel.actionSuccess
            .observe(on: MainScheduler.instance)
            .subscribe(onNext: { [weak self] action in
                guard let self = self else { return }
                let impact = UIImpactFeedbackGenerator(style: .light)
                impact.impactOccurred()

                let msg: String
                switch action {
                case .approved(let id):
                    msg = "Clock-in \(id.prefix(8))... approved."
                case .rejected(let id):
                    msg = "Clock-in \(id.prefix(8))... rejected."
                }
                self.showBanner(message: msg)
            })
            .disposed(by: disposeBag)

        viewModel.actionError
            .observe(on: MainScheduler.instance)
            .subscribe(onNext: { [weak self] message in
                let alert = UIAlertController(title: "Action Failed", message: message, preferredStyle: .alert)
                alert.addAction(UIAlertAction(title: "OK", style: .default))
                self?.present(alert, animated: true)
            })
            .disposed(by: disposeBag)
    }

    // MARK: - Review Actions

    private func presentReviewNotes(for clockIn: ClockIn, decision: ReviewDecision) {
        let alert = UIAlertController(
            title: decision == .approve ? "Approve Clock-In" : "Reject Clock-In",
            message: "Optional reviewer notes:",
            preferredStyle: .alert
        )
        alert.addTextField { tf in
            tf.placeholder = "Enter notes (optional)"
            tf.autocapitalizationType = .sentences
        }

        let actionTitle = decision == .approve ? "Approve" : "Reject"
        let actionStyle: UIAlertAction.Style = decision == .approve ? .default : .destructive
        alert.addAction(UIAlertAction(title: actionTitle, style: actionStyle) { [weak self] _ in
            let notes = alert.textFields?.first?.text ?? ""
            guard let self = self else { return }
            switch decision {
            case .approve:
                self.viewModel.approveTapped.onNext((clockInId: clockIn.id, notes: notes))
            case .reject:
                self.viewModel.rejectTapped.onNext((clockInId: clockIn.id, notes: notes))
            }
        })
        alert.addAction(UIAlertAction(title: "Cancel", style: .cancel))
        present(alert, animated: true)
    }

    private func showBanner(message: String) {
        let banner = UILabel()
        banner.translatesAutoresizingMaskIntoConstraints = false
        banner.text              = message
        banner.textColor         = .white
        banner.textAlignment     = .center
        banner.font              = UIFont.preferredFont(forTextStyle: .footnote)
        banner.backgroundColor   = .systemGreen
        banner.numberOfLines     = 1
        banner.alpha             = 0

        view.addSubview(banner)
        NSLayoutConstraint.activate([
            banner.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            banner.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            banner.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            banner.heightAnchor.constraint(equalToConstant: 36)
        ])

        UIView.animate(withDuration: 0.3, animations: { banner.alpha = 1 }) { _ in
            UIView.animate(withDuration: 0.3, delay: 1.5, animations: { banner.alpha = 0 }) { _ in
                banner.removeFromSuperview()
            }
        }
    }

    // MARK: - Private Types

    private enum ReviewDecision { case approve, reject }
}

// MARK: - UITableViewDataSource

extension ReviewQueueViewController: UITableViewDataSource {
    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        reviews.count
    }

    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: ReviewCell.reuseID, for: indexPath) as! ReviewCell
        cell.configure(with: reviews[indexPath.row])
        return cell
    }
}

// MARK: - UITableViewDelegate

extension ReviewQueueViewController: UITableViewDelegate {
    func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        let clockIn = reviews[indexPath.row]
        showExpandedDetail(for: clockIn)
    }

    // Swipe actions
    func tableView(_ tableView: UITableView,
                   trailingSwipeActionsConfigurationForRowAt indexPath: IndexPath) -> UISwipeActionsConfiguration? {
        let clockIn = reviews[indexPath.row]

        let reject = UIContextualAction(style: .destructive, title: "Reject") { [weak self] _, _, completion in
            self?.presentReviewNotes(for: clockIn, decision: .reject)
            completion(true)
        }
        reject.image = UIImage(systemName: "xmark.circle.fill")

        return UISwipeActionsConfiguration(actions: [reject])
    }

    func tableView(_ tableView: UITableView,
                   leadingSwipeActionsConfigurationForRowAt indexPath: IndexPath) -> UISwipeActionsConfiguration? {
        let clockIn = reviews[indexPath.row]

        let approve = UIContextualAction(style: .normal, title: "Approve") { [weak self] _, _, completion in
            self?.presentReviewNotes(for: clockIn, decision: .approve)
            completion(true)
        }
        approve.backgroundColor = .systemGreen
        approve.image = UIImage(systemName: "checkmark.circle.fill")

        return UISwipeActionsConfiguration(actions: [approve])
    }

    private func showExpandedDetail(for clockIn: ClockIn) {
        let fmt = DateFormatter()
        fmt.dateStyle = .medium
        fmt.timeStyle = .medium

        let coords   = "Lat: \(String(format: "%.5f", clockIn.latitude)), Lon: \(String(format: "%.5f", clockIn.longitude))"
        let riskStr  = clockIn.riskLevel.rawValue.capitalized
        let message  = """
        Submitted: \(fmt.string(from: clockIn.submittedAt))
        Location: \(coords)
        Risk Level: \(riskStr)
        Geofence OK: \(clockIn.geofenceResult)
        IP Allowed: \(clockIn.ipAllowlistResult)
        Fingerprint Match: \(clockIn.fingerprintMatch)
        Time Drift: \(String(format: "%.1f", clockIn.timeDriftSeconds))s
        """

        let alert = UIAlertController(title: "Clock-In Detail",
                                      message: message,
                                      preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "Approve", style: .default) { [weak self] _ in
            self?.presentReviewNotes(for: clockIn, decision: .approve)
        })
        alert.addAction(UIAlertAction(title: "Reject", style: .destructive) { [weak self] _ in
            self?.presentReviewNotes(for: clockIn, decision: .reject)
        })
        alert.addAction(UIAlertAction(title: "Cancel", style: .cancel))
        present(alert, animated: true)
    }
}

// MARK: - ReviewCell

private final class ReviewCell: UITableViewCell {
    static let reuseID = "ReviewCell"

    private let userIdLabel: UILabel = {
        let lbl = UILabel()
        lbl.font      = UIFont.systemFont(ofSize: 15, weight: .semibold)
        lbl.textColor = .label
        lbl.numberOfLines = 1
        return lbl
    }()

    private let timestampLabel: UILabel = {
        let lbl = UILabel()
        lbl.font      = UIFont.preferredFont(forTextStyle: .caption1)
        lbl.textColor = .secondaryLabel
        return lbl
    }()

    private let locationLabel: UILabel = {
        let lbl = UILabel()
        lbl.font      = UIFont.preferredFont(forTextStyle: .caption1)
        lbl.textColor = .secondaryLabel
        lbl.numberOfLines = 1
        return lbl
    }()

    private let riskBadge: UILabel = {
        let lbl = UILabel()
        lbl.font                              = UIFont.systemFont(ofSize: 11, weight: .bold)
        lbl.textColor                         = .white
        lbl.textAlignment                     = .center
        lbl.layer.cornerRadius                = 5
        lbl.layer.masksToBounds               = true
        return lbl
    }()

    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: style, reuseIdentifier: reuseIdentifier)
        accessoryType = .disclosureIndicator

        let textStack = UIStackView(arrangedSubviews: [userIdLabel, timestampLabel, locationLabel])
        textStack.translatesAutoresizingMaskIntoConstraints = false
        textStack.axis    = .vertical
        textStack.spacing = 3

        riskBadge.translatesAutoresizingMaskIntoConstraints = false

        let row = UIStackView(arrangedSubviews: [textStack, riskBadge])
        row.translatesAutoresizingMaskIntoConstraints = false
        row.axis      = .horizontal
        row.alignment = .center
        row.spacing   = 12

        contentView.addSubview(row)
        NSLayoutConstraint.activate([
            row.topAnchor.constraint(equalTo: contentView.topAnchor, constant: 12),
            row.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 16),
            row.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -16),
            row.bottomAnchor.constraint(equalTo: contentView.bottomAnchor, constant: -12),
            riskBadge.widthAnchor.constraint(greaterThanOrEqualToConstant: 60),
            riskBadge.heightAnchor.constraint(equalToConstant: 22)
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    func configure(with clockIn: ClockIn) {
        userIdLabel.text = "User: \(clockIn.userId.prefix(16))…"

        let fmt = DateFormatter()
        fmt.dateStyle = .short
        fmt.timeStyle = .short
        timestampLabel.text = fmt.string(from: clockIn.submittedAt)
        locationLabel.text  = "Lat: \(String(format: "%.4f", clockIn.latitude)), Lon: \(String(format: "%.4f", clockIn.longitude))"

        switch clockIn.riskLevel {
        case .low:
            riskBadge.text            = " Low "
            riskBadge.backgroundColor = .systemGreen
        case .medium:
            riskBadge.text            = " Medium "
            riskBadge.backgroundColor = .systemOrange
        case .high:
            riskBadge.text            = " High "
            riskBadge.backgroundColor = .systemRed
        }
    }
}
