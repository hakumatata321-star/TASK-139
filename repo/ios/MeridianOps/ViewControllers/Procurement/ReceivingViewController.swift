import UIKit
import RealmSwift
import Foundation

// MARK: - ReceivingLineCell

private final class ReceivingLineCell: UITableViewCell {

    static let reuseID = "ReceivingLineCell"

    // MARK: Subviews

    private let descriptionLabel: UILabel = {
        let l = UILabel()
        l.font = .systemFont(ofSize: 14, weight: .medium)
        l.textColor = .label
        l.numberOfLines = 2
        l.translatesAutoresizingMaskIntoConstraints = false
        return l
    }()

    private let skuLabel: UILabel = {
        let l = UILabel()
        l.font = .systemFont(ofSize: 11)
        l.textColor = .tertiaryLabel
        l.translatesAutoresizingMaskIntoConstraints = false
        return l
    }()

    private let orderedLabel: UILabel = {
        let l = UILabel()
        l.font = .systemFont(ofSize: 12)
        l.textColor = .secondaryLabel
        l.translatesAutoresizingMaskIntoConstraints = false
        return l
    }()

    let receivedField: UITextField = {
        let tf = UITextField()
        tf.borderStyle = .roundedRect
        tf.keyboardType = .numberPad
        tf.font = .systemFont(ofSize: 14)
        tf.placeholder = "Rcvd"
        tf.textAlignment = .center
        tf.translatesAutoresizingMaskIntoConstraints = false
        return tf
    }()

    let rejectedField: UITextField = {
        let tf = UITextField()
        tf.borderStyle = .roundedRect
        tf.keyboardType = .numberPad
        tf.font = .systemFont(ofSize: 14)
        tf.placeholder = "Rjct"
        tf.textAlignment = .center
        tf.translatesAutoresizingMaskIntoConstraints = false
        return tf
    }()

    private let receivedCaption: UILabel = {
        let l = UILabel()
        l.text = "Received"
        l.font = .systemFont(ofSize: 10)
        l.textColor = .secondaryLabel
        l.textAlignment = .center
        l.translatesAutoresizingMaskIntoConstraints = false
        return l
    }()

    private let rejectedCaption: UILabel = {
        let l = UILabel()
        l.text = "Rejected"
        l.font = .systemFont(ofSize: 10)
        l.textColor = .secondaryLabel
        l.textAlignment = .center
        l.translatesAutoresizingMaskIntoConstraints = false
        return l
    }()

    // MARK: Init

    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: style, reuseIdentifier: reuseIdentifier)
        selectionStyle = .none
        setupLayout()
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    // MARK: Layout

    private func setupLayout() {
        let receivedStack = UIStackView(arrangedSubviews: [receivedField, receivedCaption])
        receivedStack.axis = .vertical
        receivedStack.spacing = 2
        receivedStack.alignment = .center
        receivedStack.translatesAutoresizingMaskIntoConstraints = false

        let rejectedStack = UIStackView(arrangedSubviews: [rejectedField, rejectedCaption])
        rejectedStack.axis = .vertical
        rejectedStack.spacing = 2
        rejectedStack.alignment = .center
        rejectedStack.translatesAutoresizingMaskIntoConstraints = false

        [descriptionLabel, skuLabel, orderedLabel, receivedStack, rejectedStack].forEach {
            contentView.addSubview($0)
        }

        NSLayoutConstraint.activate([
            descriptionLabel.topAnchor.constraint(equalTo: contentView.topAnchor, constant: 10),
            descriptionLabel.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 16),
            descriptionLabel.trailingAnchor.constraint(equalTo: receivedStack.leadingAnchor, constant: -12),

            skuLabel.topAnchor.constraint(equalTo: descriptionLabel.bottomAnchor, constant: 2),
            skuLabel.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 16),
            skuLabel.trailingAnchor.constraint(equalTo: receivedStack.leadingAnchor, constant: -12),

            orderedLabel.topAnchor.constraint(equalTo: skuLabel.bottomAnchor, constant: 4),
            orderedLabel.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 16),
            orderedLabel.trailingAnchor.constraint(equalTo: receivedStack.leadingAnchor, constant: -12),
            orderedLabel.bottomAnchor.constraint(lessThanOrEqualTo: contentView.bottomAnchor, constant: -10),

            receivedField.widthAnchor.constraint(equalToConstant: 58),
            rejectedField.widthAnchor.constraint(equalToConstant: 58),

            receivedStack.centerYAnchor.constraint(equalTo: contentView.centerYAnchor),
            receivedStack.trailingAnchor.constraint(equalTo: rejectedStack.leadingAnchor, constant: -10),

            rejectedStack.centerYAnchor.constraint(equalTo: contentView.centerYAnchor),
            rejectedStack.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -16),

            contentView.heightAnchor.constraint(greaterThanOrEqualToConstant: 80)
        ])
    }

    // MARK: Configure

    func configure(with item: POLineItem) {
        descriptionLabel.text = item.productDescription.isEmpty ? "Line Item" : item.productDescription
        skuLabel.text = item.sku.isEmpty ? "" : "SKU: \(item.sku)"
        orderedLabel.text = "Ordered: \(item.quantity)"
        receivedField.text = item.quantity > 0 ? "\(item.quantity)" : ""
        rejectedField.text = "0"
    }
}

// MARK: - ReceivingViewController

final class ReceivingViewController: UIViewController {

    // MARK: Properties

    private let poId: String
    private var purchaseOrder: PurchaseOrder?
    private var lineItems: [POLineItem] = []

    // MARK: Subviews

    private let scrollView: UIScrollView = {
        let sv = UIScrollView()
        sv.keyboardDismissMode = .interactive
        sv.alwaysBounceVertical = true
        sv.translatesAutoresizingMaskIntoConstraints = false
        return sv
    }()

    private let contentView: UIView = {
        let v = UIView()
        v.translatesAutoresizingMaskIntoConstraints = false
        return v
    }()

    private let formCard: UIView = {
        let v = UIView()
        v.backgroundColor = .secondarySystemBackground
        v.layer.cornerRadius = 12
        v.layer.masksToBounds = true
        v.translatesAutoresizingMaskIntoConstraints = false
        return v
    }()

    private let notesHeaderLabel: UILabel = {
        let l = UILabel()
        l.text = "INSPECTOR NOTES"
        l.font = .systemFont(ofSize: 12, weight: .semibold)
        l.textColor = .secondaryLabel
        l.translatesAutoresizingMaskIntoConstraints = false
        return l
    }()

    private let notesTextView: UITextView = {
        let tv = UITextView()
        tv.font = .systemFont(ofSize: 15)
        tv.textColor = .label
        tv.backgroundColor = .tertiarySystemBackground
        tv.layer.cornerRadius = 8
        tv.layer.masksToBounds = true
        tv.translatesAutoresizingMaskIntoConstraints = false
        return tv
    }()

    private let statusHeaderLabel: UILabel = {
        let l = UILabel()
        l.text = "OVERALL STATUS"
        l.font = .systemFont(ofSize: 12, weight: .semibold)
        l.textColor = .secondaryLabel
        l.translatesAutoresizingMaskIntoConstraints = false
        return l
    }()

    private let statusSegmentedControl: UISegmentedControl = {
        let sc = UISegmentedControl(items: ["Pass", "Partial", "Fail"])
        sc.selectedSegmentIndex = 0
        sc.translatesAutoresizingMaskIntoConstraints = false
        return sc
    }()

    private let lineItemsHeaderLabel: UILabel = {
        let l = UILabel()
        l.text = "LINE ITEMS"
        l.font = .systemFont(ofSize: 12, weight: .semibold)
        l.textColor = .secondaryLabel
        l.translatesAutoresizingMaskIntoConstraints = false
        return l
    }()

    private lazy var tableView: UITableView = {
        let tv = UITableView(frame: .zero, style: .plain)
        tv.register(ReceivingLineCell.self, forCellReuseIdentifier: ReceivingLineCell.reuseID)
        tv.rowHeight = UITableView.automaticDimension
        tv.estimatedRowHeight = 90
        tv.isScrollEnabled = false
        tv.separatorInset = UIEdgeInsets(top: 0, left: 16, bottom: 0, right: 0)
        tv.layer.cornerRadius = 8
        tv.layer.masksToBounds = true
        tv.dataSource = self
        tv.translatesAutoresizingMaskIntoConstraints = false
        return tv
    }()

    private var tableHeightConstraint: NSLayoutConstraint!

    private let loadingOverlay: UIActivityIndicatorView = {
        let ai = UIActivityIndicatorView(style: .large)
        ai.hidesWhenStopped = true
        ai.translatesAutoresizingMaskIntoConstraints = false
        return ai
    }()

    private lazy var submitButton: UIBarButtonItem = UIBarButtonItem(
        title: "Submit",
        style: .done,
        target: self,
        action: #selector(submitTapped)
    )

    // MARK: Init

    init(poId: String) {
        self.poId = poId
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    // MARK: Lifecycle

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "Receive Goods"
        view.backgroundColor = .systemGroupedBackground
        setupUI()
        loadData()
    }

    // MARK: Setup

    private func setupUI() {
        navigationItem.rightBarButtonItem = submitButton

        view.addSubview(scrollView)
        scrollView.addSubview(contentView)
        view.addSubview(loadingOverlay)

        contentView.addSubview(formCard)
        formCard.addSubview(notesHeaderLabel)
        formCard.addSubview(notesTextView)
        formCard.addSubview(statusHeaderLabel)
        formCard.addSubview(statusSegmentedControl)

        contentView.addSubview(lineItemsHeaderLabel)
        contentView.addSubview(tableView)

        tableHeightConstraint = tableView.heightAnchor.constraint(equalToConstant: 0)
        tableHeightConstraint.isActive = true

        NSLayoutConstraint.activate([
            scrollView.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            scrollView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            scrollView.bottomAnchor.constraint(equalTo: view.bottomAnchor),

            contentView.topAnchor.constraint(equalTo: scrollView.topAnchor),
            contentView.leadingAnchor.constraint(equalTo: scrollView.leadingAnchor),
            contentView.trailingAnchor.constraint(equalTo: scrollView.trailingAnchor),
            contentView.bottomAnchor.constraint(equalTo: scrollView.bottomAnchor),
            contentView.widthAnchor.constraint(equalTo: scrollView.widthAnchor),

            // Form card
            formCard.topAnchor.constraint(equalTo: contentView.topAnchor, constant: 16),
            formCard.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 16),
            formCard.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -16),

            notesHeaderLabel.topAnchor.constraint(equalTo: formCard.topAnchor, constant: 14),
            notesHeaderLabel.leadingAnchor.constraint(equalTo: formCard.leadingAnchor, constant: 16),
            notesHeaderLabel.trailingAnchor.constraint(equalTo: formCard.trailingAnchor, constant: -16),

            notesTextView.topAnchor.constraint(equalTo: notesHeaderLabel.bottomAnchor, constant: 8),
            notesTextView.leadingAnchor.constraint(equalTo: formCard.leadingAnchor, constant: 16),
            notesTextView.trailingAnchor.constraint(equalTo: formCard.trailingAnchor, constant: -16),
            notesTextView.heightAnchor.constraint(equalToConstant: 90),

            statusHeaderLabel.topAnchor.constraint(equalTo: notesTextView.bottomAnchor, constant: 16),
            statusHeaderLabel.leadingAnchor.constraint(equalTo: formCard.leadingAnchor, constant: 16),
            statusHeaderLabel.trailingAnchor.constraint(equalTo: formCard.trailingAnchor, constant: -16),

            statusSegmentedControl.topAnchor.constraint(equalTo: statusHeaderLabel.bottomAnchor, constant: 8),
            statusSegmentedControl.leadingAnchor.constraint(equalTo: formCard.leadingAnchor, constant: 16),
            statusSegmentedControl.trailingAnchor.constraint(equalTo: formCard.trailingAnchor, constant: -16),
            statusSegmentedControl.bottomAnchor.constraint(equalTo: formCard.bottomAnchor, constant: -16),

            // Line items section
            lineItemsHeaderLabel.topAnchor.constraint(equalTo: formCard.bottomAnchor, constant: 20),
            lineItemsHeaderLabel.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 16),
            lineItemsHeaderLabel.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -16),

            tableView.topAnchor.constraint(equalTo: lineItemsHeaderLabel.bottomAnchor, constant: 8),
            tableView.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 16),
            tableView.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -16),
            tableView.bottomAnchor.constraint(equalTo: contentView.bottomAnchor, constant: -24),

            loadingOverlay.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            loadingOverlay.centerYAnchor.constraint(equalTo: view.centerYAnchor)
        ])
    }

    // MARK: Data

    private func loadData() {
        let realm = RealmManager.shared.realm
        guard let po = realm.objects(PurchaseOrder.self).filter("id == %@", poId).first else {
            showErrorAlert(message: "Purchase order not found.")
            return
        }
        purchaseOrder = po
        lineItems = Array(po.lineItems)
        tableView.reloadData()
        updateTableHeight()
    }

    private func updateTableHeight() {
        tableView.layoutIfNeeded()
        tableHeightConstraint.constant = tableView.contentSize.height
    }

    // MARK: Submit

    @objc private func submitTapped() {
        guard let po = purchaseOrder else { return }

        let statusLabels = ["pass", "partial", "fail"]
        let overallStatus = statusLabels[statusSegmentedControl.selectedSegmentIndex]
        let notes = notesTextView.text.trimmingCharacters(in: .whitespacesAndNewlines)

        // Collect inspector ID from session; fall back gracefully
        let realm = RealmManager.shared.realm
        let inspectorId = realm.objects(Session.self).first?.userId ?? "unknown"

        // Build line inputs from visible cells
        var lineInputs: [ReceivingLineInput] = []
        for (index, item) in lineItems.enumerated() {
            let indexPath = IndexPath(row: index, section: 0)
            guard let cell = tableView.cellForRow(at: indexPath) as? ReceivingLineCell else {
                // Cell not on screen — use full ordered qty, no discrepancy
                let input = ReceivingLineInput(
                    lineItemId: item.id,
                    orderedQuantity: item.quantity,
                    receivedQuantity: item.quantity,
                    discrepancyReason: .none,
                    notes: ""
                )
                lineInputs.append(input)
                continue
            }

            let receivedText = cell.receivedField.text ?? ""
            let rejectedText = cell.rejectedField.text ?? ""
            let received = Int(receivedText) ?? item.quantity
            let rejected = Int(rejectedText) ?? 0

            var reason: DiscrepancyReason = .none
            if received != item.quantity { reason = .quantity }
            if rejected > 0 { reason = .damage }

            let input = ReceivingLineInput(
                lineItemId: item.id,
                orderedQuantity: item.quantity,
                receivedQuantity: received,
                discrepancyReason: reason,
                notes: rejected > 0 ? "Rejected: \(rejected)" : ""
            )
            lineInputs.append(input)
        }

        // Validate: PO must be in approved status
        guard po.status == .approved else {
            showErrorAlert(message: "This purchase order is not in 'Approved' status and cannot be received.\n\nCurrent status: \(po.status.rawValue.capitalized)")
            return
        }

        submitButton.isEnabled = false
        loadingOverlay.startAnimating()

        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            guard let self = self else { return }
            do {
                let record = try ReceivingRepository.shared.recordReceiving(
                    purchaseOrderId: self.poId,
                    inspectorId: inspectorId,
                    lineResults: lineInputs,
                    overallNotes: notes.isEmpty ? "Overall: \(overallStatus)" : "Overall: \(overallStatus) — \(notes)"
                )
                DispatchQueue.main.async {
                    self.loadingOverlay.stopAnimating()
                    self.submitButton.isEnabled = true
                    self.showSuccessAlert(recordId: record.id)
                }
            } catch {
                DispatchQueue.main.async {
                    self.loadingOverlay.stopAnimating()
                    self.submitButton.isEnabled = true
                    self.showErrorAlert(message: error.localizedDescription)
                }
            }
        }
    }

    // MARK: Alerts

    private func showSuccessAlert(recordId: String) {
        let alert = UIAlertController(
            title: "Receiving Recorded",
            message: "Goods have been received and the record saved successfully.\n\nRecord ID: \(recordId.prefix(8))…",
            preferredStyle: .alert
        )
        alert.addAction(UIAlertAction(title: "OK", style: .default) { [weak self] _ in
            self?.navigationController?.popViewController(animated: true)
        })
        present(alert, animated: true)
    }

    private func showErrorAlert(message: String) {
        let alert = UIAlertController(title: "Error", message: message, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "OK", style: .default))
        present(alert, animated: true)
    }
}

// MARK: - UITableViewDataSource

extension ReceivingViewController: UITableViewDataSource {

    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        lineItems.count
    }

    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        guard let cell = tableView.dequeueReusableCell(
            withIdentifier: ReceivingLineCell.reuseID, for: indexPath
        ) as? ReceivingLineCell else {
            return UITableViewCell()
        }
        cell.configure(with: lineItems[indexPath.row])
        return cell
    }
}
