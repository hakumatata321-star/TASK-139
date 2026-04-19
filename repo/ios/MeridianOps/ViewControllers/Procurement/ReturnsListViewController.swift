import UIKit
import RealmSwift
import Foundation

// MARK: - ReturnCell

private final class ReturnCell: UITableViewCell {

    static let reuseID = "ReturnCell"

    // MARK: Subviews

    private let returnNumberLabel: UILabel = {
        let l = UILabel()
        l.font = .systemFont(ofSize: 15, weight: .semibold)
        l.textColor = .label
        l.translatesAutoresizingMaskIntoConstraints = false
        return l
    }()

    private let dateLabel: UILabel = {
        let l = UILabel()
        l.font = .systemFont(ofSize: 12)
        l.textColor = .tertiaryLabel
        l.translatesAutoresizingMaskIntoConstraints = false
        return l
    }()

    private let amountLabel: UILabel = {
        let l = UILabel()
        l.font = .systemFont(ofSize: 15, weight: .semibold)
        l.textColor = .label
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

    private let poRefLabel: UILabel = {
        let l = UILabel()
        l.font = .systemFont(ofSize: 12)
        l.textColor = .secondaryLabel
        l.translatesAutoresizingMaskIntoConstraints = false
        return l
    }()

    // MARK: Init

    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: style, reuseIdentifier: reuseIdentifier)
        setupLayout()
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    // MARK: Layout

    private func setupLayout() {
        [returnNumberLabel, dateLabel, amountLabel, statusBadge, poRefLabel].forEach {
            contentView.addSubview($0)
        }

        NSLayoutConstraint.activate([
            returnNumberLabel.topAnchor.constraint(equalTo: contentView.topAnchor, constant: 10),
            returnNumberLabel.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 16),

            amountLabel.topAnchor.constraint(equalTo: contentView.topAnchor, constant: 10),
            amountLabel.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -16),
            amountLabel.leadingAnchor.constraint(greaterThanOrEqualTo: returnNumberLabel.trailingAnchor, constant: 8),

            poRefLabel.topAnchor.constraint(equalTo: returnNumberLabel.bottomAnchor, constant: 3),
            poRefLabel.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 16),

            statusBadge.topAnchor.constraint(equalTo: poRefLabel.bottomAnchor, constant: 6),
            statusBadge.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 16),
            statusBadge.heightAnchor.constraint(equalToConstant: 20),
            statusBadge.widthAnchor.constraint(greaterThanOrEqualToConstant: 60),
            statusBadge.bottomAnchor.constraint(equalTo: contentView.bottomAnchor, constant: -10),

            dateLabel.centerYAnchor.constraint(equalTo: statusBadge.centerYAnchor),
            dateLabel.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -16)
        ])
    }

    // MARK: Configure

    func configure(with ret: PurchaseReturn) {
        returnNumberLabel.text = ret.returnNumber.isEmpty
            ? "RET-\(ret.id.prefix(8))"
            : ret.returnNumber

        let df = DateFormatter()
        df.dateStyle = .medium
        df.timeStyle = .none
        dateLabel.text = df.string(from: ret.createdAt)

        let nf = NumberFormatter()
        nf.numberStyle = .currency
        amountLabel.text = nf.string(from: NSNumber(value: ret.totalReturnAmount))

        poRefLabel.text = ret.purchaseOrderId.isEmpty
            ? ""
            : "PO ref: \(ret.purchaseOrderId.prefix(8))…"

        switch ret.status {
        case .pending:
            applyBadge("  Pending  ", textColor: .systemOrange,
                       bgColor: UIColor.systemOrange.withAlphaComponent(0.12))
        case .approved:
            applyBadge("  Approved  ", textColor: .systemGreen,
                       bgColor: UIColor.systemGreen.withAlphaComponent(0.12))
        case .rejected:
            applyBadge("  Rejected  ", textColor: .systemRed,
                       bgColor: UIColor.systemRed.withAlphaComponent(0.12))
        case .processed:
            applyBadge("  Processed  ", textColor: .systemBlue,
                       bgColor: UIColor.systemBlue.withAlphaComponent(0.12))
        }
    }

    private func applyBadge(_ text: String, textColor: UIColor, bgColor: UIColor) {
        statusBadge.text = text
        statusBadge.textColor = textColor
        statusBadge.backgroundColor = bgColor
    }
}

// MARK: - ReturnsListViewController

final class ReturnsListViewController: UIViewController {

    // MARK: Properties

    private var returns: [PurchaseReturn] = []

    // MARK: Subviews

    private lazy var tableView: UITableView = {
        let tv = UITableView(frame: .zero, style: .plain)
        tv.register(ReturnCell.self, forCellReuseIdentifier: ReturnCell.reuseID)
        tv.rowHeight = UITableView.automaticDimension
        tv.estimatedRowHeight = 88
        tv.separatorInset = UIEdgeInsets(top: 0, left: 16, bottom: 0, right: 0)
        tv.dataSource = self
        tv.delegate = self
        tv.translatesAutoresizingMaskIntoConstraints = false
        return tv
    }()

    private lazy var emptyStateView: EmptyStateView = {
        let v = EmptyStateView.make(
            image: UIImage(systemName: "arrow.uturn.backward.circle"),
            title: "No Returns",
            message: "Purchase returns will appear here.",
            actionTitle: "New Return",
            action: { [weak self] in self?.showNewReturnAlert() }
        )
        v.translatesAutoresizingMaskIntoConstraints = false
        v.isHidden = true
        return v
    }()

    private let loadingIndicator: UIActivityIndicatorView = {
        let ai = UIActivityIndicatorView(style: .medium)
        ai.hidesWhenStopped = true
        ai.translatesAutoresizingMaskIntoConstraints = false
        return ai
    }()

    private lazy var refreshControl: UIRefreshControl = {
        let rc = UIRefreshControl()
        rc.addTarget(self, action: #selector(handleRefresh), for: .valueChanged)
        return rc
    }()

    private lazy var addButton: UIBarButtonItem = UIBarButtonItem(
        barButtonSystemItem: .add,
        target: self,
        action: #selector(addTapped)
    )

    // MARK: Init

    init() {
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    // MARK: Lifecycle

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "Returns"
        view.backgroundColor = .systemBackground
        setupUI()
        loadData()
    }

    // MARK: Setup

    private func setupUI() {
        navigationItem.rightBarButtonItem = addButton

        view.addSubview(tableView)
        view.addSubview(emptyStateView)
        view.addSubview(loadingIndicator)

        tableView.refreshControl = refreshControl

        NSLayoutConstraint.activate([
            tableView.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            tableView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            tableView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            tableView.bottomAnchor.constraint(equalTo: view.bottomAnchor),

            emptyStateView.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            emptyStateView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            emptyStateView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            emptyStateView.bottomAnchor.constraint(equalTo: view.bottomAnchor),

            loadingIndicator.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            loadingIndicator.centerYAnchor.constraint(equalTo: view.centerYAnchor)
        ])
    }

    // MARK: Data

    private func loadData() {
        loadingIndicator.startAnimating()

        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let results = ReturnRepository.shared.getAll(status: nil, supplierId: nil)
            DispatchQueue.main.async {
                guard let self = self else { return }
                self.loadingIndicator.stopAnimating()
                self.refreshControl.endRefreshing()
                self.returns = results
                self.tableView.reloadData()
                self.updateEmptyState()
            }
        }
    }

    private func updateEmptyState() {
        let isEmpty = returns.isEmpty
        emptyStateView.isHidden = !isEmpty
        tableView.isHidden = isEmpty
    }

    // MARK: Actions

    @objc private func handleRefresh() {
        loadData()
    }

    @objc private func addTapped() {
        showNewReturnAlert()
    }

    private func showNewReturnAlert() {
        let alert = UIAlertController(
            title: "New Return",
            message: "Enter the Purchase Order ID and reason for return.",
            preferredStyle: .alert
        )

        alert.addTextField { tf in
            tf.placeholder = "Purchase Order ID"
            tf.autocapitalizationType = .allCharacters
            tf.clearButtonMode = .whileEditing
        }
        alert.addTextField { tf in
            tf.placeholder = "Reason (e.g. damaged goods)"
            tf.autocapitalizationType = .sentences
            tf.clearButtonMode = .whileEditing
        }

        alert.addAction(UIAlertAction(title: "Cancel", style: .cancel))
        alert.addAction(UIAlertAction(title: "Create", style: .default) { [weak self, weak alert] _ in
            guard let self = self else { return }
            let poIdText = alert?.textFields?[0].text?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            let reasonText = alert?.textFields?[1].text?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""

            guard !poIdText.isEmpty else {
                self.showErrorAlert(message: "A Purchase Order ID is required to create a return.")
                return
            }

            self.createReturn(poId: poIdText, reason: reasonText)
        })

        present(alert, animated: true)
    }

    private func createReturn(poId: String, reason: String) {
        let realm = RealmManager.shared.realm

        // Resolve the PO and its linked receiving record
        guard let po = realm.objects(PurchaseOrder.self).filter("id == %@", poId).first else {
            showErrorAlert(message: "No purchase order found with ID: \(poId)")
            return
        }

        guard let receivingRecord = realm.objects(ReceivingRecord.self)
            .filter("purchaseOrderId == %@", poId)
            .sorted(byKeyPath: "receivedDate", ascending: false)
            .first else {
            showErrorAlert(message: "No receiving record found for this purchase order. Goods must be received before a return can be raised.")
            return
        }

        guard !po.lineItems.isEmpty else {
            showErrorAlert(message: "This purchase order has no line items.")
            return
        }

        let inspectorId = realm.objects(Session.self).first?.userId ?? "unknown"

        // Build a return line for each PO line item
        let lineInputs: [ReturnLineInput] = po.lineItems.map { item in
            ReturnLineInput(
                poLineItemId: item.id,
                returnQuantity: item.receivedQuantity > 0 ? item.receivedQuantity : item.quantity,
                returnAmount: item.lineTotal,
                reason: .damage,
                notes: reason
            )
        }

        loadingIndicator.startAnimating()
        addButton.isEnabled = false

        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            guard let self = self else { return }
            do {
                _ = try ReturnRepository.shared.createReturn(
                    receivingRecordId: receivingRecord.id,
                    purchaseOrderId: poId,
                    supplierId: po.supplierId,
                    lineItems: lineInputs,
                    requestedById: inspectorId
                )
                DispatchQueue.main.async {
                    self.loadingIndicator.stopAnimating()
                    self.addButton.isEnabled = true
                    self.loadData()
                }
            } catch {
                DispatchQueue.main.async {
                    self.loadingIndicator.stopAnimating()
                    self.addButton.isEnabled = true
                    self.showErrorAlert(message: error.localizedDescription)
                }
            }
        }
    }

    private func showErrorAlert(message: String) {
        let alert = UIAlertController(title: "Error", message: message, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "OK", style: .default))
        present(alert, animated: true)
    }
}

// MARK: - UITableViewDataSource & Delegate

extension ReturnsListViewController: UITableViewDataSource, UITableViewDelegate {

    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        returns.count
    }

    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        guard let cell = tableView.dequeueReusableCell(
            withIdentifier: ReturnCell.reuseID, for: indexPath
        ) as? ReturnCell else {
            return UITableViewCell()
        }
        cell.configure(with: returns[indexPath.row])
        cell.accessoryType = .disclosureIndicator
        return cell
    }

    func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        let ret = returns[indexPath.row]

        let df = DateFormatter()
        df.dateStyle = .long
        df.timeStyle = .short

        let nf = NumberFormatter()
        nf.numberStyle = .currency

        let message = """
Return #: \(ret.returnNumber.isEmpty ? ret.id.prefix(8) + "…" : ret.returnNumber)
Status: \(ret.status.rawValue.capitalized)
Amount: \(nf.string(from: NSNumber(value: ret.totalReturnAmount)) ?? "$0.00")
Created: \(df.string(from: ret.createdAt))
\(ret.approvalNotes.isEmpty ? "" : "\nNotes: \(ret.approvalNotes)")
"""
        let alert = UIAlertController(title: "Return Detail", message: message, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "Close", style: .default))
        present(alert, animated: true)
    }

    func tableView(_ tableView: UITableView, titleForHeaderInSection section: Int) -> String? {
        returns.isEmpty ? nil : "\(returns.count) Return\(returns.count == 1 ? "" : "s")"
    }
}
