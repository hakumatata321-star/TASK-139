import UIKit
import RxSwift
import RxCocoa

// MARK: - POCell

private final class POCell: UITableViewCell {

    static let reuseID = "POCell"

    private let poNumberLabel: UILabel = {
        let l = UILabel()
        l.font = .systemFont(ofSize: 15, weight: .semibold)
        l.textColor = .label
        l.translatesAutoresizingMaskIntoConstraints = false
        return l
    }()

    private let supplierLabel: UILabel = {
        let l = UILabel()
        l.font = .systemFont(ofSize: 13)
        l.textColor = .secondaryLabel
        l.translatesAutoresizingMaskIntoConstraints = false
        return l
    }()

    private let totalLabel: UILabel = {
        let l = UILabel()
        l.font = .systemFont(ofSize: 15, weight: .semibold)
        l.textColor = .label
        l.textAlignment = .right
        l.translatesAutoresizingMaskIntoConstraints = false
        return l
    }()

    private let dateLabel: UILabel = {
        let l = UILabel()
        l.font = .systemFont(ofSize: 12)
        l.textColor = .tertiaryLabel
        l.textAlignment = .right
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

    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: style, reuseIdentifier: reuseIdentifier)
        setupLayout()
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    private func setupLayout() {
        [poNumberLabel, supplierLabel, totalLabel, dateLabel, statusBadge].forEach {
            contentView.addSubview($0)
        }

        NSLayoutConstraint.activate([
            poNumberLabel.topAnchor.constraint(equalTo: contentView.topAnchor, constant: 10),
            poNumberLabel.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 16),

            totalLabel.topAnchor.constraint(equalTo: contentView.topAnchor, constant: 10),
            totalLabel.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -16),
            totalLabel.leadingAnchor.constraint(greaterThanOrEqualTo: poNumberLabel.trailingAnchor, constant: 8),

            supplierLabel.topAnchor.constraint(equalTo: poNumberLabel.bottomAnchor, constant: 3),
            supplierLabel.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 16),

            statusBadge.topAnchor.constraint(equalTo: supplierLabel.bottomAnchor, constant: 6),
            statusBadge.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 16),
            statusBadge.heightAnchor.constraint(equalToConstant: 20),
            statusBadge.widthAnchor.constraint(greaterThanOrEqualToConstant: 60),
            statusBadge.bottomAnchor.constraint(equalTo: contentView.bottomAnchor, constant: -10),

            dateLabel.centerYAnchor.constraint(equalTo: statusBadge.centerYAnchor),
            dateLabel.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -16)
        ])
    }

    func configure(with po: PurchaseOrder, supplierName: String) {
        poNumberLabel.text = po.poNumber.isEmpty ? "PO-\(po.id.prefix(8))" : po.poNumber
        supplierLabel.text = supplierName

        let f = NumberFormatter(); f.numberStyle = .currency
        totalLabel.text = f.string(from: NSNumber(value: po.totalAmount))

        let df = DateFormatter(); df.dateStyle = .medium; df.timeStyle = .none
        dateLabel.text = df.string(from: po.createdAt)

        switch po.status {
        case .draft:
            statusBadge.text = "  Draft  "; statusBadge.textColor = .systemGray
            statusBadge.backgroundColor = UIColor.systemGray.withAlphaComponent(0.12)
        case .submitted:
            statusBadge.text = "  Submitted  "; statusBadge.textColor = .systemBlue
            statusBadge.backgroundColor = UIColor.systemBlue.withAlphaComponent(0.12)
        case .approved:
            statusBadge.text = "  Approved  "; statusBadge.textColor = .systemGreen
            statusBadge.backgroundColor = UIColor.systemGreen.withAlphaComponent(0.12)
        case .received:
            statusBadge.text = "  Received  "; statusBadge.textColor = .systemTeal
            statusBadge.backgroundColor = UIColor.systemTeal.withAlphaComponent(0.12)
        case .closed:
            statusBadge.text = "  Closed  "; statusBadge.textColor = .systemPurple
            statusBadge.backgroundColor = UIColor.systemPurple.withAlphaComponent(0.12)
        case .cancelled:
            statusBadge.text = "  Cancelled  "; statusBadge.textColor = .systemRed
            statusBadge.backgroundColor = UIColor.systemRed.withAlphaComponent(0.12)
        }
    }
}

// MARK: - FilterTab

private final class FilterTabBar: UIView {

    struct Tab {
        let title: String
        let status: POStatus?
    }

    private let tabs: [Tab] = [
        Tab(title: "All", status: nil),
        Tab(title: "Draft", status: .draft),
        Tab(title: "Submitted", status: .submitted),
        Tab(title: "Approved", status: .approved),
        Tab(title: "Received", status: .received),
        Tab(title: "Closed", status: .closed)
    ]

    private let scrollView: UIScrollView = {
        let sv = UIScrollView()
        sv.showsHorizontalScrollIndicator = false
        sv.translatesAutoresizingMaskIntoConstraints = false
        return sv
    }()

    private let stackView: UIStackView = {
        let sv = UIStackView()
        sv.axis = .horizontal
        sv.spacing = 8
        sv.translatesAutoresizingMaskIntoConstraints = false
        return sv
    }()

    private var tabButtons: [UIButton] = []

    var selectedStatus: BehaviorRelay<POStatus?> = BehaviorRelay(value: nil)

    override init(frame: CGRect) {
        super.init(frame: frame)
        setupUI()
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    private func setupUI() {
        backgroundColor = .systemBackground
        translatesAutoresizingMaskIntoConstraints = false

        addSubview(scrollView)
        scrollView.addSubview(stackView)

        NSLayoutConstraint.activate([
            scrollView.topAnchor.constraint(equalTo: topAnchor),
            scrollView.leadingAnchor.constraint(equalTo: leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: trailingAnchor),
            scrollView.bottomAnchor.constraint(equalTo: bottomAnchor),

            stackView.topAnchor.constraint(equalTo: scrollView.topAnchor, constant: 8),
            stackView.leadingAnchor.constraint(equalTo: scrollView.leadingAnchor, constant: 16),
            stackView.trailingAnchor.constraint(equalTo: scrollView.trailingAnchor, constant: -16),
            stackView.bottomAnchor.constraint(equalTo: scrollView.bottomAnchor, constant: -8),
            stackView.heightAnchor.constraint(equalTo: scrollView.heightAnchor, constant: -16)
        ])

        for (index, tab) in tabs.enumerated() {
            let btn = UIButton(type: .system)
            btn.setTitle(tab.title, for: .normal)
            btn.titleLabel?.font = .systemFont(ofSize: 13, weight: .medium)
            btn.layer.cornerRadius = 14
            btn.clipsToBounds = true
            btn.contentEdgeInsets = UIEdgeInsets(top: 6, left: 14, bottom: 6, right: 14)
            btn.tag = index
            btn.addTarget(self, action: #selector(tabTapped(_:)), for: .touchUpInside)
            btn.heightAnchor.constraint(greaterThanOrEqualToConstant: 32).isActive = true

            if index == 0 {
                btn.backgroundColor = .systemBlue
                btn.setTitleColor(.white, for: .normal)
            } else {
                btn.backgroundColor = UIColor.systemGray5
                btn.setTitleColor(.secondaryLabel, for: .normal)
            }

            stackView.addArrangedSubview(btn)
            tabButtons.append(btn)
        }
    }

    @objc private func tabTapped(_ sender: UIButton) {
        for (i, btn) in tabButtons.enumerated() {
            if i == sender.tag {
                btn.backgroundColor = .systemBlue
                btn.setTitleColor(.white, for: .normal)
            } else {
                btn.backgroundColor = UIColor.systemGray5
                btn.setTitleColor(.secondaryLabel, for: .normal)
            }
        }
        selectedStatus.accept(tabs[sender.tag].status)
    }
}

// MARK: - POListViewController

final class POListViewController: UIViewController {

    // MARK: Properties

    private let viewModel: POListViewModel
    private let disposeBag = DisposeBag()
    private var purchaseOrders: [PurchaseOrder] = []
    private var supplierNames: [String: String] = [:]

    // MARK: Subviews

    private let filterTabBar = FilterTabBar()

    private lazy var tableView: UITableView = {
        let tv = UITableView(frame: .zero, style: .plain)
        tv.register(POCell.self, forCellReuseIdentifier: POCell.reuseID)
        tv.rowHeight = UITableView.automaticDimension
        tv.estimatedRowHeight = 85
        tv.separatorInset = UIEdgeInsets(top: 0, left: 16, bottom: 0, right: 0)
        tv.translatesAutoresizingMaskIntoConstraints = false
        tv.delegate = self
        tv.dataSource = self
        return tv
    }()

    private let summaryBar: UIView = {
        let v = UIView()
        v.backgroundColor = UIColor.secondarySystemBackground
        v.translatesAutoresizingMaskIntoConstraints = false
        return v
    }()

    private let summaryLabel: UILabel = {
        let l = UILabel()
        l.font = .systemFont(ofSize: 14)
        l.textColor = .secondaryLabel
        l.translatesAutoresizingMaskIntoConstraints = false
        return l
    }()

    private let totalValueLabel: UILabel = {
        let l = UILabel()
        l.font = .systemFont(ofSize: 15, weight: .semibold)
        l.textColor = .label
        l.translatesAutoresizingMaskIntoConstraints = false
        return l
    }()

    private let loadingIndicator: UIActivityIndicatorView = {
        let ai = UIActivityIndicatorView(style: .medium)
        ai.hidesWhenStopped = true
        ai.translatesAutoresizingMaskIntoConstraints = false
        return ai
    }()

    private lazy var refreshControl = UIRefreshControl()

    private lazy var addButton = UIBarButtonItem(barButtonSystemItem: .add, target: nil, action: nil)

    // MARK: Init

    init(viewModel: POListViewModel) {
        self.viewModel = viewModel
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    // MARK: Lifecycle

    override func viewDidLoad() {
        super.viewDidLoad()
        setupUI()
        bindViewModel()
    }

    // MARK: Setup

    private func setupUI() {
        title = "Purchase Orders"
        view.backgroundColor = .systemBackground

        navigationItem.rightBarButtonItem = addButton

        // Summary bar
        summaryBar.addSubview(summaryLabel)
        summaryBar.addSubview(totalValueLabel)

        let topSeparator = UIView()
        topSeparator.backgroundColor = .separator
        topSeparator.translatesAutoresizingMaskIntoConstraints = false
        summaryBar.addSubview(topSeparator)

        view.addSubview(filterTabBar)
        view.addSubview(tableView)
        view.addSubview(summaryBar)
        view.addSubview(loadingIndicator)

        tableView.refreshControl = refreshControl

        NSLayoutConstraint.activate([
            filterTabBar.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            filterTabBar.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            filterTabBar.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            filterTabBar.heightAnchor.constraint(equalToConstant: 52),

            tableView.topAnchor.constraint(equalTo: filterTabBar.bottomAnchor),
            tableView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            tableView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            tableView.bottomAnchor.constraint(equalTo: summaryBar.topAnchor),

            summaryBar.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            summaryBar.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            summaryBar.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor),
            summaryBar.heightAnchor.constraint(equalToConstant: 56),

            topSeparator.topAnchor.constraint(equalTo: summaryBar.topAnchor),
            topSeparator.leadingAnchor.constraint(equalTo: summaryBar.leadingAnchor),
            topSeparator.trailingAnchor.constraint(equalTo: summaryBar.trailingAnchor),
            topSeparator.heightAnchor.constraint(equalToConstant: 0.5),

            summaryLabel.leadingAnchor.constraint(equalTo: summaryBar.leadingAnchor, constant: 16),
            summaryLabel.centerYAnchor.constraint(equalTo: summaryBar.centerYAnchor),

            totalValueLabel.trailingAnchor.constraint(equalTo: summaryBar.trailingAnchor, constant: -16),
            totalValueLabel.centerYAnchor.constraint(equalTo: summaryBar.centerYAnchor),

            loadingIndicator.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            loadingIndicator.centerYAnchor.constraint(equalTo: view.centerYAnchor)
        ])
    }

    // MARK: Binding

    private func bindViewModel() {
        // Filter tabs -> viewModel
        filterTabBar.selectedStatus
            .distinctUntilChanged { $0 == $1 }
            .bind(to: viewModel.statusFilter)
            .disposed(by: disposeBag)

        // Refresh -> viewModel
        refreshControl.rx.controlEvent(.valueChanged)
            .bind(to: viewModel.refreshTrigger)
            .disposed(by: disposeBag)

        // Add button -> viewModel
        addButton.rx.tap
            .bind(to: viewModel.addTapped)
            .disposed(by: disposeBag)

        // POs -> table
        viewModel.purchaseOrders
            .drive(onNext: { [weak self] orders in
                guard let self = self else { return }
                self.purchaseOrders = orders
                self.tableView.reloadData()
                self.refreshControl.endRefreshing()
                self.summaryLabel.text = "\(orders.count) Order\(orders.count == 1 ? "" : "s")"
            })
            .disposed(by: disposeBag)

        // Total value -> summary bar
        viewModel.totalValue
            .drive(onNext: { [weak self] total in
                let f = NumberFormatter()
                f.numberStyle = .currency
                self?.totalValueLabel.text = f.string(from: NSNumber(value: total))
            })
            .disposed(by: disposeBag)

        // Loading
        viewModel.isLoading
            .drive(onNext: { [weak self] loading in
                guard let self = self else { return }
                loading ? self.loadingIndicator.startAnimating() : self.loadingIndicator.stopAnimating()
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

    /// Call this to provide supplier name lookup (keyed by supplierId)
    func setSupplierNames(_ names: [String: String]) {
        supplierNames = names
        tableView.reloadData()
    }
}

// MARK: - UITableViewDataSource & Delegate

extension POListViewController: UITableViewDataSource, UITableViewDelegate {

    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        purchaseOrders.count
    }

    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        guard let cell = tableView.dequeueReusableCell(withIdentifier: POCell.reuseID, for: indexPath) as? POCell else {
            return UITableViewCell()
        }
        let po = purchaseOrders[indexPath.row]
        let supplierName = supplierNames[po.supplierId] ?? po.supplierRef
        cell.configure(with: po, supplierName: supplierName)
        cell.accessoryType = .disclosureIndicator
        return cell
    }

    func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        let po = purchaseOrders[indexPath.row]
        viewModel.selectedPO.onNext(po.id)
    }
}
