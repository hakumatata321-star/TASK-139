import UIKit
import RxSwift
import RxCocoa

// MARK: - ClockInHistoryCell

private final class ClockInHistoryCell: UITableViewCell {

    static let reuseID = "ClockInHistoryCell"

    private let dateTimeLabel: UILabel = {
        let l = UILabel()
        l.font = .systemFont(ofSize: 15, weight: .semibold)
        l.textColor = .label
        l.translatesAutoresizingMaskIntoConstraints = false
        return l
    }()

    private let locationLabel: UILabel = {
        let l = UILabel()
        l.font = .systemFont(ofSize: 13)
        l.textColor = .secondaryLabel
        l.translatesAutoresizingMaskIntoConstraints = false
        return l
    }()

    private let riskBadgeView: RiskBadgeView = {
        let v = RiskBadgeView()
        v.translatesAutoresizingMaskIntoConstraints = false
        return v
    }()

    private let statusBadge: UILabel = {
        let l = UILabel()
        l.font = .systemFont(ofSize: 11, weight: .medium)
        l.textAlignment = .center
        l.layer.cornerRadius = 8
        l.clipsToBounds = true
        l.translatesAutoresizingMaskIntoConstraints = false
        return l
    }()

    private let geofenceIcon: UIImageView = {
        let iv = UIImageView()
        iv.contentMode = .scaleAspectFit
        iv.translatesAutoresizingMaskIntoConstraints = false
        iv.widthAnchor.constraint(equalToConstant: 16).isActive = true
        iv.heightAnchor.constraint(equalToConstant: 16).isActive = true
        return iv
    }()

    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: style, reuseIdentifier: reuseIdentifier)
        setupLayout()
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    private func setupLayout() {
        [dateTimeLabel, locationLabel, riskBadgeView, statusBadge, geofenceIcon].forEach {
            contentView.addSubview($0)
        }

        NSLayoutConstraint.activate([
            dateTimeLabel.topAnchor.constraint(equalTo: contentView.topAnchor, constant: 10),
            dateTimeLabel.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 16),

            riskBadgeView.centerYAnchor.constraint(equalTo: dateTimeLabel.centerYAnchor),
            riskBadgeView.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -16),

            locationLabel.topAnchor.constraint(equalTo: dateTimeLabel.bottomAnchor, constant: 3),
            locationLabel.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 16),

            geofenceIcon.centerYAnchor.constraint(equalTo: locationLabel.centerYAnchor),
            geofenceIcon.leadingAnchor.constraint(equalTo: locationLabel.trailingAnchor, constant: 6),

            statusBadge.topAnchor.constraint(equalTo: locationLabel.bottomAnchor, constant: 6),
            statusBadge.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 16),
            statusBadge.heightAnchor.constraint(equalToConstant: 20),
            statusBadge.widthAnchor.constraint(greaterThanOrEqualToConstant: 65),
            statusBadge.bottomAnchor.constraint(equalTo: contentView.bottomAnchor, constant: -10)
        ])
    }

    func configure(with clockIn: ClockIn, locationName: String) {
        let df = DateFormatter()
        df.dateStyle = .medium
        df.timeStyle = .short
        dateTimeLabel.text = df.string(from: clockIn.submittedAt)

        locationLabel.text = locationName.isEmpty ? "Lat: \(String(format: "%.4f", clockIn.latitude)), Lon: \(String(format: "%.4f", clockIn.longitude))" : locationName

        // Geofence icon
        let gfImage = UIImage(systemName: clockIn.geofenceResult ? "checkmark.circle.fill" : "xmark.circle.fill")
        geofenceIcon.image = gfImage
        geofenceIcon.tintColor = clockIn.geofenceResult ? .systemGreen : .systemRed

        // Risk badge
        switch clockIn.riskLevel {
        case .low: riskBadgeView.level = .low
        case .medium: riskBadgeView.level = .medium
        case .high: riskBadgeView.level = .high
        }

        // Status badge
        switch clockIn.status {
        case .approved:
            statusBadge.text = "  Approved  "
            statusBadge.textColor = .systemGreen
            statusBadge.backgroundColor = UIColor.systemGreen.withAlphaComponent(0.12)
        case .pending:
            statusBadge.text = "  Pending  "
            statusBadge.textColor = .systemOrange
            statusBadge.backgroundColor = UIColor.systemOrange.withAlphaComponent(0.12)
        case .rejected:
            statusBadge.text = "  Rejected  "
            statusBadge.textColor = .systemRed
            statusBadge.backgroundColor = UIColor.systemRed.withAlphaComponent(0.12)
        }
    }
}

// MARK: - ClockInHistoryViewController

final class ClockInHistoryViewController: UIViewController {

    // MARK: Types

    enum StatusFilter: String, CaseIterable {
        case all = "All"
        case approved = "Approved"
        case pending = "Pending"
        case rejected = "Rejected"

        var clockInStatus: ClockInStatus? {
            switch self {
            case .all: return nil
            case .approved: return .approved
            case .pending: return .pending
            case .rejected: return .rejected
            }
        }
    }

    // MARK: Properties

    private var allClockIns: [ClockIn] = []
    private var filteredClockIns: [ClockIn] = []
    private var locationNames: [String: String] = [:]
    private let disposeBag = DisposeBag()

    private var startDate: Date = Calendar.current.date(byAdding: .month, value: -1, to: Date()) ?? Date()
    private var endDate: Date = Date()
    private var currentStatusFilter: StatusFilter = .all

    // MARK: Callbacks

    var onSelectClockIn: ((ClockIn) -> Void)?

    // MARK: Subviews

    private lazy var tableView: UITableView = {
        let tv = UITableView(frame: .zero, style: .plain)
        tv.register(ClockInHistoryCell.self, forCellReuseIdentifier: ClockInHistoryCell.reuseID)
        tv.rowHeight = UITableView.automaticDimension
        tv.estimatedRowHeight = 85
        tv.separatorInset = UIEdgeInsets(top: 0, left: 16, bottom: 0, right: 0)
        tv.translatesAutoresizingMaskIntoConstraints = false
        tv.delegate = self
        tv.dataSource = self
        return tv
    }()

    private lazy var filterToolbar: UIToolbar = {
        let tb = UIToolbar()
        tb.translatesAutoresizingMaskIntoConstraints = false
        return tb
    }()

    private lazy var statusSegment: UISegmentedControl = {
        let sc = UISegmentedControl(items: StatusFilter.allCases.map { $0.rawValue })
        sc.selectedSegmentIndex = 0
        sc.addTarget(self, action: #selector(statusFilterChanged(_:)), for: .valueChanged)
        return sc
    }()

    private lazy var dateRangeButton: UIBarButtonItem = {
        UIBarButtonItem(title: dateRangeTitle(), style: .plain, target: self, action: #selector(showDateRangePicker))
    }()

    private let loadingIndicator: UIActivityIndicatorView = {
        let ai = UIActivityIndicatorView(style: .medium)
        ai.hidesWhenStopped = true
        ai.translatesAutoresizingMaskIntoConstraints = false
        return ai
    }()

    private let emptyStateView: EmptyStateView = {
        let v = EmptyStateView()
        v.image = UIImage(systemName: "clock.badge.xmark")
        v.title = "No Clock-Ins"
        v.message = "No clock-in records match your current filters."
        v.isHidden = true
        v.translatesAutoresizingMaskIntoConstraints = false
        return v
    }()

    private lazy var refreshControl = UIRefreshControl()

    // MARK: Init

    init() {
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    // MARK: Lifecycle

    override func viewDidLoad() {
        super.viewDidLoad()
        setupUI()
    }

    // MARK: Setup

    private func setupUI() {
        title = "Clock-In History"
        view.backgroundColor = .systemBackground

        navigationItem.rightBarButtonItem = dateRangeButton

        // Segment below nav
        let segmentContainer = UIView()
        segmentContainer.backgroundColor = .systemBackground
        segmentContainer.translatesAutoresizingMaskIntoConstraints = false

        segmentContainer.addSubview(statusSegment)
        statusSegment.translatesAutoresizingMaskIntoConstraints = false

        let bottomBorder = UIView()
        bottomBorder.backgroundColor = .separator
        bottomBorder.translatesAutoresizingMaskIntoConstraints = false
        segmentContainer.addSubview(bottomBorder)

        NSLayoutConstraint.activate([
            statusSegment.topAnchor.constraint(equalTo: segmentContainer.topAnchor, constant: 8),
            statusSegment.leadingAnchor.constraint(equalTo: segmentContainer.leadingAnchor, constant: 16),
            statusSegment.trailingAnchor.constraint(equalTo: segmentContainer.trailingAnchor, constant: -16),
            statusSegment.bottomAnchor.constraint(equalTo: segmentContainer.bottomAnchor, constant: -8),
            statusSegment.heightAnchor.constraint(equalToConstant: 32),

            bottomBorder.bottomAnchor.constraint(equalTo: segmentContainer.bottomAnchor),
            bottomBorder.leadingAnchor.constraint(equalTo: segmentContainer.leadingAnchor),
            bottomBorder.trailingAnchor.constraint(equalTo: segmentContainer.trailingAnchor),
            bottomBorder.heightAnchor.constraint(equalToConstant: 0.5)
        ])

        tableView.refreshControl = refreshControl
        refreshControl.addTarget(self, action: #selector(refreshPulled), for: .valueChanged)

        view.addSubview(segmentContainer)
        view.addSubview(tableView)
        view.addSubview(emptyStateView)
        view.addSubview(loadingIndicator)

        NSLayoutConstraint.activate([
            segmentContainer.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            segmentContainer.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            segmentContainer.trailingAnchor.constraint(equalTo: view.trailingAnchor),

            tableView.topAnchor.constraint(equalTo: segmentContainer.bottomAnchor),
            tableView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            tableView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            tableView.bottomAnchor.constraint(equalTo: view.bottomAnchor),

            emptyStateView.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            emptyStateView.centerYAnchor.constraint(equalTo: view.centerYAnchor),
            emptyStateView.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 32),
            emptyStateView.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -32),

            loadingIndicator.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            loadingIndicator.centerYAnchor.constraint(equalTo: view.centerYAnchor)
        ])
    }

    // MARK: Public API

    func setClockIns(_ clockIns: [ClockIn], locationNames: [String: String] = [:]) {
        allClockIns = clockIns.sorted { $0.submittedAt > $1.submittedAt }
        self.locationNames = locationNames
        applyFilters()
    }

    func setLoading(_ loading: Bool) {
        if loading {
            loadingIndicator.startAnimating()
        } else {
            loadingIndicator.stopAnimating()
            refreshControl.endRefreshing()
        }
    }

    // MARK: Filtering

    private func applyFilters() {
        var result = allClockIns

        // Date range filter
        result = result.filter {
            $0.submittedAt >= startDate &&
            $0.submittedAt <= Calendar.current.date(byAdding: .day, value: 1, to: endDate)!
        }

        // Status filter
        if let status = currentStatusFilter.clockInStatus {
            result = result.filter { $0.status == status }
        }

        filteredClockIns = result
        tableView.reloadData()
        emptyStateView.isHidden = !filteredClockIns.isEmpty
    }

    // MARK: Date range

    private func dateRangeTitle() -> String {
        let df = DateFormatter(); df.dateStyle = .short; df.timeStyle = .none
        return "\(df.string(from: startDate)) – \(df.string(from: endDate))"
    }

    @objc private func showDateRangePicker() {
        let alert = UIAlertController(title: "Filter Date Range", message: nil, preferredStyle: .actionSheet)

        let ranges: [(String, Int)] = [
            ("Last 7 Days", -7),
            ("Last 30 Days", -30),
            ("Last 90 Days", -90),
            ("Last 6 Months", -180),
            ("All Time", -3650)
        ]

        for (title, days) in ranges {
            alert.addAction(UIAlertAction(title: title, style: .default) { [weak self] _ in
                guard let self = self else { return }
                self.endDate = Date()
                self.startDate = Calendar.current.date(byAdding: .day, value: days, to: Date()) ?? Date()
                self.dateRangeButton.title = self.dateRangeTitle()
                self.applyFilters()
            })
        }
        alert.addAction(UIAlertAction(title: "Cancel", style: .cancel))

        if let popover = alert.popoverPresentationController {
            popover.barButtonItem = dateRangeButton
        }
        present(alert, animated: true)
    }

    // MARK: Actions

    @objc private func statusFilterChanged(_ sender: UISegmentedControl) {
        currentStatusFilter = StatusFilter.allCases[sender.selectedSegmentIndex]
        applyFilters()
    }

    @objc private func refreshPulled() {
        // Notify coordinator/parent to reload data
        NotificationCenter.default.post(name: NSNotification.Name("ClockInHistoryRefresh"), object: nil)
    }
}

// MARK: - UITableViewDataSource & Delegate

extension ClockInHistoryViewController: UITableViewDataSource, UITableViewDelegate {

    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        filteredClockIns.count
    }

    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        guard let cell = tableView.dequeueReusableCell(withIdentifier: ClockInHistoryCell.reuseID, for: indexPath) as? ClockInHistoryCell else {
            return UITableViewCell()
        }
        let record = filteredClockIns[indexPath.row]
        let locationName = locationNames[record.siteId] ?? record.tagSite
        cell.configure(with: record, locationName: locationName)
        cell.accessoryType = .disclosureIndicator
        return cell
    }

    func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        onSelectClockIn?(filteredClockIns[indexPath.row])
    }

    func tableView(_ tableView: UITableView, titleForHeaderInSection section: Int) -> String? {
        "\(filteredClockIns.count) record\(filteredClockIns.count == 1 ? "" : "s")"
    }
}
