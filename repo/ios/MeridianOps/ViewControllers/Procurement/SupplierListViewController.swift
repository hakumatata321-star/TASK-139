import UIKit
import RxSwift
import RxCocoa

// MARK: - SupplierCell

private final class SupplierCell: UITableViewCell {

    static let reuseID = "SupplierCell"

    // MARK: Subviews

    private let initialsView: UIView = {
        let v = UIView()
        v.layer.cornerRadius = 22
        v.clipsToBounds = true
        v.translatesAutoresizingMaskIntoConstraints = false
        return v
    }()

    private let initialsLabel: UILabel = {
        let l = UILabel()
        l.font = .systemFont(ofSize: 16, weight: .semibold)
        l.textAlignment = .center
        l.translatesAutoresizingMaskIntoConstraints = false
        return l
    }()

    private let nameLabel: UILabel = {
        let l = UILabel()
        l.font = .systemFont(ofSize: 16, weight: .semibold)
        l.textColor = .label
        l.translatesAutoresizingMaskIntoConstraints = false
        return l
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

    private let creditLabel: UILabel = {
        let l = UILabel()
        l.font = .systemFont(ofSize: 12)
        l.textColor = .secondaryLabel
        l.translatesAutoresizingMaskIntoConstraints = false
        return l
    }()

    private let creditProgressView: UIProgressView = {
        let p = UIProgressView(progressViewStyle: .default)
        p.layer.cornerRadius = 3
        p.clipsToBounds = true
        p.translatesAutoresizingMaskIntoConstraints = false
        return p
    }()

    // MARK: Init

    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: style, reuseIdentifier: reuseIdentifier)
        setupLayout()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    // MARK: Layout

    private func setupLayout() {
        initialsView.addSubview(initialsLabel)

        [initialsView, nameLabel, statusBadge, creditLabel, creditProgressView].forEach {
            contentView.addSubview($0)
        }

        NSLayoutConstraint.activate([
            // Initials view
            initialsView.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 16),
            initialsView.centerYAnchor.constraint(equalTo: contentView.centerYAnchor),
            initialsView.widthAnchor.constraint(equalToConstant: 44),
            initialsView.heightAnchor.constraint(equalToConstant: 44),

            // Initials label inside initials view
            initialsLabel.centerXAnchor.constraint(equalTo: initialsView.centerXAnchor),
            initialsLabel.centerYAnchor.constraint(equalTo: initialsView.centerYAnchor),

            // Name label
            nameLabel.topAnchor.constraint(equalTo: contentView.topAnchor, constant: 12),
            nameLabel.leadingAnchor.constraint(equalTo: initialsView.trailingAnchor, constant: 12),

            // Status badge
            statusBadge.centerYAnchor.constraint(equalTo: nameLabel.centerYAnchor),
            statusBadge.leadingAnchor.constraint(equalTo: nameLabel.trailingAnchor, constant: 8),
            statusBadge.trailingAnchor.constraint(lessThanOrEqualTo: contentView.trailingAnchor, constant: -16),
            statusBadge.heightAnchor.constraint(equalToConstant: 20),
            statusBadge.widthAnchor.constraint(greaterThanOrEqualToConstant: 60),

            // Credit label
            creditLabel.topAnchor.constraint(equalTo: nameLabel.bottomAnchor, constant: 4),
            creditLabel.leadingAnchor.constraint(equalTo: initialsView.trailingAnchor, constant: 12),
            creditLabel.trailingAnchor.constraint(lessThanOrEqualTo: contentView.trailingAnchor, constant: -16),

            // Progress bar
            creditProgressView.topAnchor.constraint(equalTo: creditLabel.bottomAnchor, constant: 4),
            creditProgressView.leadingAnchor.constraint(equalTo: initialsView.trailingAnchor, constant: 12),
            creditProgressView.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -16),
            creditProgressView.heightAnchor.constraint(equalToConstant: 6),
            creditProgressView.bottomAnchor.constraint(equalTo: contentView.bottomAnchor, constant: -12)
        ])
    }

    // MARK: Configure

    func configure(with supplier: Supplier) {
        // Initials
        let words = supplier.name.split(separator: " ")
        let initials = words.prefix(2).compactMap { $0.first }.map { String($0) }.joined()
        initialsLabel.text = initials.uppercased()

        let colorIndex = abs(supplier.name.hashValue) % initialsColors.count
        initialsView.backgroundColor = initialsColors[colorIndex].withAlphaComponent(0.2)
        initialsLabel.textColor = initialsColors[colorIndex]

        nameLabel.text = supplier.name

        // Status badge
        switch supplier.status {
        case .active:
            statusBadge.text = "  Active  "
            statusBadge.textColor = .systemGreen
            statusBadge.backgroundColor = UIColor.systemGreen.withAlphaComponent(0.12)
        case .inactive:
            statusBadge.text = "  Inactive  "
            statusBadge.textColor = .systemGray
            statusBadge.backgroundColor = UIColor.systemGray.withAlphaComponent(0.12)
        case .suspended:
            statusBadge.text = "  Suspended  "
            statusBadge.textColor = .systemRed
            statusBadge.backgroundColor = UIColor.systemRed.withAlphaComponent(0.12)
        }

        // Credit
        let available = max(0, supplier.creditLimit - supplier.outstandingBalance)
        let formatter = NumberFormatter()
        formatter.numberStyle = .currency
        formatter.maximumFractionDigits = 0
        let availableStr = formatter.string(from: NSNumber(value: available)) ?? "$0"
        let limitStr = formatter.string(from: NSNumber(value: supplier.creditLimit)) ?? "$0"
        creditLabel.text = "Available: \(availableStr) / \(limitStr)"

        let ratio = supplier.creditLimit > 0 ? Float(supplier.outstandingBalance / supplier.creditLimit) : 0
        creditProgressView.progress = min(1.0, ratio)
        creditProgressView.progressTintColor = ratio > 0.8 ? .systemRed : ratio > 0.5 ? .systemOrange : .systemGreen
        creditProgressView.trackTintColor = UIColor.systemGray.withAlphaComponent(0.2)
    }

    private let initialsColors: [UIColor] = [
        .systemBlue, .systemPurple, .systemTeal, .systemIndigo, .systemCyan, .systemMint
    ]
}

// MARK: - SupplierListViewController

final class SupplierListViewController: UIViewController {

    // MARK: Properties

    private let viewModel: SupplierListViewModel
    private let disposeBag = DisposeBag()
    private let isAdmin: Bool

    var onPOListTapped: (() -> Void)?

    private var suppliers: [Supplier] = []

    // MARK: Subviews

    private let searchController: UISearchController = {
        let sc = UISearchController(searchResultsController: nil)
        sc.obscuresBackgroundDuringPresentation = false
        sc.searchBar.placeholder = "Search suppliers..."
        return sc
    }()

    private lazy var tableView: UITableView = {
        let tv = UITableView(frame: .zero, style: .plain)
        tv.register(SupplierCell.self, forCellReuseIdentifier: SupplierCell.reuseID)
        tv.rowHeight = UITableView.automaticDimension
        tv.estimatedRowHeight = 80
        tv.separatorInset = UIEdgeInsets(top: 0, left: 72, bottom: 0, right: 0)
        tv.translatesAutoresizingMaskIntoConstraints = false
        return tv
    }()

    private let loadingIndicator: UIActivityIndicatorView = {
        let ai = UIActivityIndicatorView(style: .medium)
        ai.hidesWhenStopped = true
        ai.translatesAutoresizingMaskIntoConstraints = false
        return ai
    }()

    private lazy var refreshControl: UIRefreshControl = {
        let rc = UIRefreshControl()
        return rc
    }()

    private lazy var addButton: UIBarButtonItem = {
        UIBarButtonItem(barButtonSystemItem: .add, target: nil, action: nil)
    }()

    // MARK: Init

    init(viewModel: SupplierListViewModel, isAdmin: Bool = false) {
        self.viewModel = viewModel
        self.isAdmin = isAdmin
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    // MARK: Lifecycle

    override func viewDidLoad() {
        super.viewDidLoad()
        setupUI()
        bindViewModel()
    }

    // MARK: Setup

    private func setupUI() {
        title = "Suppliers"
        view.backgroundColor = .systemBackground

        // Navigation
        navigationItem.searchController = searchController
        navigationItem.hidesSearchBarWhenScrolling = false
        definesPresentationContext = true

        if isAdmin {
            navigationItem.rightBarButtonItem = addButton
        }

        // Table
        tableView.refreshControl = refreshControl
        tableView.delegate = self
        view.addSubview(tableView)

        // Loading
        view.addSubview(loadingIndicator)

        NSLayoutConstraint.activate([
            tableView.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            tableView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            tableView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            tableView.bottomAnchor.constraint(equalTo: view.bottomAnchor),

            loadingIndicator.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            loadingIndicator.centerYAnchor.constraint(equalTo: view.centerYAnchor)
        ])
    }

    // MARK: Binding

    private func bindViewModel() {
        // Search text -> viewModel
        searchController.searchBar.rx.text
            .orEmpty
            .distinctUntilChanged()
            .bind(to: viewModel.searchText)
            .disposed(by: disposeBag)

        // Refresh control -> viewModel
        refreshControl.rx.controlEvent(.valueChanged)
            .bind(to: viewModel.refreshTrigger)
            .disposed(by: disposeBag)

        // Add button -> viewModel
        if isAdmin {
            addButton.rx.tap
                .bind(to: viewModel.addTapped)
                .disposed(by: disposeBag)
        }

        // Suppliers -> table
        viewModel.suppliers
            .drive(onNext: { [weak self] suppliers in
                guard let self = self else { return }
                self.suppliers = suppliers
                self.tableView.reloadData()
                self.refreshControl.endRefreshing()
            })
            .disposed(by: disposeBag)

        // Loading state
        viewModel.isLoading
            .drive(onNext: { [weak self] loading in
                guard let self = self else { return }
                if loading {
                    self.loadingIndicator.startAnimating()
                } else {
                    self.loadingIndicator.stopAnimating()
                }
            })
            .disposed(by: disposeBag)

        // Error
        viewModel.error
            .observe(on: MainScheduler.instance)
            .subscribe(onNext: { [weak self] message in
                guard let self = self else { return }
                let alert = UIAlertController(title: "Error", message: message, preferredStyle: .alert)
                alert.addAction(UIAlertAction(title: "OK", style: .default))
                self.present(alert, animated: true)
            })
            .disposed(by: disposeBag)
    }
}

// MARK: - UITableViewDelegate

extension SupplierListViewController: UITableViewDelegate, UITableViewDataSource {

    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        suppliers.count
    }

    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        guard let cell = tableView.dequeueReusableCell(withIdentifier: SupplierCell.reuseID, for: indexPath) as? SupplierCell else {
            return UITableViewCell()
        }
        cell.configure(with: suppliers[indexPath.row])
        cell.accessoryType = .disclosureIndicator
        return cell
    }

    func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        let supplier = suppliers[indexPath.row]
        viewModel.selectedSupplier.onNext(supplier.id)
    }
}
