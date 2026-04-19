import UIKit
import RxSwift
import RxCocoa

// MARK: - LineItemCell

private final class LineItemCell: UITableViewCell {

    static let reuseID = "LineItemCell"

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

    private let qtyLabel: UILabel = {
        let l = UILabel()
        l.font = .systemFont(ofSize: 13)
        l.textColor = .secondaryLabel
        l.translatesAutoresizingMaskIntoConstraints = false
        return l
    }()

    private let unitPriceLabel: UILabel = {
        let l = UILabel()
        l.font = .systemFont(ofSize: 13)
        l.textColor = .secondaryLabel
        l.translatesAutoresizingMaskIntoConstraints = false
        return l
    }()

    private let lineTotalLabel: UILabel = {
        let l = UILabel()
        l.font = .systemFont(ofSize: 14, weight: .semibold)
        l.textColor = .label
        l.textAlignment = .right
        l.translatesAutoresizingMaskIntoConstraints = false
        return l
    }()

    private let discrepancyBadge: UILabel = {
        let l = UILabel()
        l.font = .systemFont(ofSize: 11, weight: .medium)
        l.textAlignment = .center
        l.layer.cornerRadius = 8
        l.clipsToBounds = true
        l.isHidden = true
        l.translatesAutoresizingMaskIntoConstraints = false
        return l
    }()

    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: style, reuseIdentifier: reuseIdentifier)
        setupLayout()
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    private func setupLayout() {
        [descriptionLabel, skuLabel, qtyLabel, unitPriceLabel, lineTotalLabel, discrepancyBadge].forEach {
            contentView.addSubview($0)
        }

        NSLayoutConstraint.activate([
            descriptionLabel.topAnchor.constraint(equalTo: contentView.topAnchor, constant: 10),
            descriptionLabel.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 16),
            descriptionLabel.trailingAnchor.constraint(equalTo: lineTotalLabel.leadingAnchor, constant: -8),

            skuLabel.topAnchor.constraint(equalTo: descriptionLabel.bottomAnchor, constant: 2),
            skuLabel.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 16),

            qtyLabel.topAnchor.constraint(equalTo: skuLabel.bottomAnchor, constant: 4),
            qtyLabel.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 16),

            unitPriceLabel.centerYAnchor.constraint(equalTo: qtyLabel.centerYAnchor),
            unitPriceLabel.leadingAnchor.constraint(equalTo: qtyLabel.trailingAnchor, constant: 12),

            discrepancyBadge.topAnchor.constraint(equalTo: qtyLabel.bottomAnchor, constant: 6),
            discrepancyBadge.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 16),
            discrepancyBadge.heightAnchor.constraint(equalToConstant: 20),
            discrepancyBadge.bottomAnchor.constraint(equalTo: contentView.bottomAnchor, constant: -10),

            lineTotalLabel.topAnchor.constraint(equalTo: contentView.topAnchor, constant: 10),
            lineTotalLabel.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -16),
            lineTotalLabel.widthAnchor.constraint(equalToConstant: 90)
        ])
    }

    func configure(with item: POLineItem) {
        descriptionLabel.text = item.productDescription
        skuLabel.text = item.sku.isEmpty ? "" : "SKU: \(item.sku)"

        let f = NumberFormatter(); f.numberStyle = .currency
        qtyLabel.text = "Qty: \(item.quantity)"
        unitPriceLabel.text = "@ \(f.string(from: NSNumber(value: item.unitPrice)) ?? "$0")"
        lineTotalLabel.text = f.string(from: NSNumber(value: item.lineTotal))

        switch item.discrepancyReason {
        case .none:
            discrepancyBadge.isHidden = true
        case .quantity:
            configureBadge("Qty Discrepancy", color: .systemOrange)
        case .damage:
            configureBadge("Damage", color: .systemRed)
        case .wrongItem:
            configureBadge("Wrong Item", color: .systemRed)
        }
    }

    private func configureBadge(_ text: String, color: UIColor) {
        discrepancyBadge.isHidden = false
        discrepancyBadge.text = "  \(text)  "
        discrepancyBadge.textColor = color
        discrepancyBadge.backgroundColor = color.withAlphaComponent(0.12)
    }
}

// MARK: - StatusHistoryCell

private final class StatusHistoryCell: UITableViewCell {

    static let reuseID = "StatusHistoryCell"

    private let dotView: UIView = {
        let v = UIView()
        v.layer.cornerRadius = 5
        v.translatesAutoresizingMaskIntoConstraints = false
        return v
    }()

    private let lineView: UIView = {
        let v = UIView()
        v.backgroundColor = .separator
        v.translatesAutoresizingMaskIntoConstraints = false
        return v
    }()

    private let statusLabel: UILabel = {
        let l = UILabel()
        l.font = .systemFont(ofSize: 14, weight: .medium)
        l.textColor = .label
        l.translatesAutoresizingMaskIntoConstraints = false
        return l
    }()

    private let dateLabel: UILabel = {
        let l = UILabel()
        l.font = .systemFont(ofSize: 12)
        l.textColor = .secondaryLabel
        l.translatesAutoresizingMaskIntoConstraints = false
        return l
    }()

    private let notesLabel: UILabel = {
        let l = UILabel()
        l.font = .systemFont(ofSize: 12)
        l.textColor = .tertiaryLabel
        l.numberOfLines = 0
        l.translatesAutoresizingMaskIntoConstraints = false
        return l
    }()

    private var isLast: Bool = false

    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: style, reuseIdentifier: reuseIdentifier)
        selectionStyle = .none
        setupLayout()
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    private func setupLayout() {
        [dotView, lineView, statusLabel, dateLabel, notesLabel].forEach { contentView.addSubview($0) }

        NSLayoutConstraint.activate([
            dotView.topAnchor.constraint(equalTo: contentView.topAnchor, constant: 14),
            dotView.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 18),
            dotView.widthAnchor.constraint(equalToConstant: 10),
            dotView.heightAnchor.constraint(equalToConstant: 10),

            lineView.topAnchor.constraint(equalTo: dotView.bottomAnchor),
            lineView.bottomAnchor.constraint(equalTo: contentView.bottomAnchor),
            lineView.centerXAnchor.constraint(equalTo: dotView.centerXAnchor),
            lineView.widthAnchor.constraint(equalToConstant: 1.5),

            statusLabel.topAnchor.constraint(equalTo: contentView.topAnchor, constant: 10),
            statusLabel.leadingAnchor.constraint(equalTo: dotView.trailingAnchor, constant: 12),
            statusLabel.trailingAnchor.constraint(equalTo: dateLabel.leadingAnchor, constant: -8),

            dateLabel.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -16),
            dateLabel.centerYAnchor.constraint(equalTo: statusLabel.centerYAnchor),

            notesLabel.topAnchor.constraint(equalTo: statusLabel.bottomAnchor, constant: 2),
            notesLabel.leadingAnchor.constraint(equalTo: dotView.trailingAnchor, constant: 12),
            notesLabel.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -16),
            notesLabel.bottomAnchor.constraint(equalTo: contentView.bottomAnchor, constant: -10)
        ])
    }

    func configure(with history: POStatusHistory, isLast: Bool) {
        self.isLast = isLast

        switch history.status {
        case .draft: statusLabel.text = "Draft"; dotView.backgroundColor = .systemGray
        case .submitted: statusLabel.text = "Submitted"; dotView.backgroundColor = .systemBlue
        case .approved: statusLabel.text = "Approved"; dotView.backgroundColor = .systemGreen
        case .received: statusLabel.text = "Received"; dotView.backgroundColor = .systemTeal
        case .closed: statusLabel.text = "Closed"; dotView.backgroundColor = .systemPurple
        case .cancelled: statusLabel.text = "Cancelled"; dotView.backgroundColor = .systemRed
        }

        let df = DateFormatter(); df.dateStyle = .medium; df.timeStyle = .short
        dateLabel.text = df.string(from: history.changedAt)
        notesLabel.text = history.notes
        lineView.isHidden = isLast
    }
}

// MARK: - PODetailViewController

final class PODetailViewController: UIViewController {

    // MARK: Data

    var purchaseOrder: PurchaseOrder? { didSet { populateData() } }
    var supplierName: String = "" { didSet { populateData() } }

    var onSubmit: (() -> Void)?
    var onApprove: (() -> Void)?
    var onReceive: (() -> Void)?
    var onReceivingTapped: ((String) -> Void)?

    // MARK: Subviews

    private let scrollView: UIScrollView = {
        let sv = UIScrollView()
        sv.translatesAutoresizingMaskIntoConstraints = false
        return sv
    }()

    private let contentStack: UIStackView = {
        let sv = UIStackView()
        sv.axis = .vertical
        sv.spacing = 0
        sv.translatesAutoresizingMaskIntoConstraints = false
        return sv
    }()

    // MARK: Header labels

    private let poNumberLabel: UILabel = {
        let l = UILabel()
        l.font = .systemFont(ofSize: 22, weight: .bold)
        l.textColor = .label
        l.translatesAutoresizingMaskIntoConstraints = false
        return l
    }()

    private let supplierLabel: UILabel = {
        let l = UILabel()
        l.font = .systemFont(ofSize: 15)
        l.textColor = .secondaryLabel
        l.translatesAutoresizingMaskIntoConstraints = false
        return l
    }()

    private let statusBadgeLabel: UILabel = {
        let l = UILabel()
        l.font = .systemFont(ofSize: 13, weight: .medium)
        l.textAlignment = .center
        l.layer.cornerRadius = 10
        l.clipsToBounds = true
        l.translatesAutoresizingMaskIntoConstraints = false
        return l
    }()

    private let dateLabel: UILabel = {
        let l = UILabel()
        l.font = .systemFont(ofSize: 13)
        l.textColor = .tertiaryLabel
        l.translatesAutoresizingMaskIntoConstraints = false
        return l
    }()

    // MARK: Line items table

    private lazy var lineItemsTable: UITableView = {
        let tv = UITableView()
        tv.register(LineItemCell.self, forCellReuseIdentifier: LineItemCell.reuseID)
        tv.rowHeight = UITableView.automaticDimension
        tv.estimatedRowHeight = 80
        tv.isScrollEnabled = false
        tv.translatesAutoresizingMaskIntoConstraints = false
        tv.dataSource = self
        tv.tag = 1
        return tv
    }()

    private var lineItemsHeightConstraint: NSLayoutConstraint!

    // MARK: Total

    private let totalLabel: UILabel = {
        let l = UILabel()
        l.font = .systemFont(ofSize: 18, weight: .bold)
        l.textColor = .label
        l.textAlignment = .right
        l.translatesAutoresizingMaskIntoConstraints = false
        return l
    }()

    // MARK: Action buttons

    private lazy var submitButton: UIButton = {
        makeActionButton("Submit PO", color: .systemBlue)
    }()

    private lazy var approveButton: UIButton = {
        makeActionButton("Approve PO", color: .systemGreen)
    }()

    private lazy var receiveButton: UIButton = {
        makeActionButton("Mark Received", color: .systemTeal)
    }()

    // MARK: Status history table

    private lazy var historyTable: UITableView = {
        let tv = UITableView()
        tv.register(StatusHistoryCell.self, forCellReuseIdentifier: StatusHistoryCell.reuseID)
        tv.rowHeight = UITableView.automaticDimension
        tv.estimatedRowHeight = 60
        tv.isScrollEnabled = false
        tv.separatorStyle = .none
        tv.translatesAutoresizingMaskIntoConstraints = false
        tv.dataSource = self
        tv.tag = 2
        return tv
    }()

    private var historyHeightConstraint: NSLayoutConstraint!

    // MARK: Init

    init() {
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    // MARK: Lifecycle

    override func viewDidLoad() {
        super.viewDidLoad()
        setupUI()
        populateData()
    }

    // MARK: Setup

    private func setupUI() {
        title = "PO Detail"
        view.backgroundColor = .systemBackground
        navigationItem.largeTitleDisplayMode = .never

        view.addSubview(scrollView)
        scrollView.addSubview(contentStack)

        NSLayoutConstraint.activate([
            scrollView.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            scrollView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            scrollView.bottomAnchor.constraint(equalTo: view.bottomAnchor),

            contentStack.topAnchor.constraint(equalTo: scrollView.topAnchor),
            contentStack.leadingAnchor.constraint(equalTo: scrollView.leadingAnchor),
            contentStack.trailingAnchor.constraint(equalTo: scrollView.trailingAnchor),
            contentStack.bottomAnchor.constraint(equalTo: scrollView.bottomAnchor),
            contentStack.widthAnchor.constraint(equalTo: scrollView.widthAnchor)
        ])

        buildSections()
    }

    private func buildSections() {
        // Header card
        let headerCard = buildHeaderCard()
        contentStack.addArrangedSubview(headerCard)

        // Line Items
        contentStack.addArrangedSubview(makeSectionHeader("Line Items"))
        lineItemsHeightConstraint = lineItemsTable.heightAnchor.constraint(equalToConstant: 0)
        lineItemsHeightConstraint.isActive = true
        contentStack.addArrangedSubview(lineItemsTable)

        // Total row
        let totalRow = buildTotalRow()
        contentStack.addArrangedSubview(totalRow)

        // Action buttons
        let actionStack = buildActionStack()
        contentStack.addArrangedSubview(actionStack)

        // Status History
        contentStack.addArrangedSubview(makeSectionHeader("Status Timeline"))
        historyHeightConstraint = historyTable.heightAnchor.constraint(equalToConstant: 0)
        historyHeightConstraint.isActive = true
        contentStack.addArrangedSubview(historyTable)

        // Spacer
        let spacer = UIView()
        spacer.heightAnchor.constraint(equalToConstant: 32).isActive = true
        spacer.translatesAutoresizingMaskIntoConstraints = false
        contentStack.addArrangedSubview(spacer)
    }

    private func buildHeaderCard() -> UIView {
        let card = UIView()
        card.backgroundColor = UIColor.secondarySystemBackground
        card.translatesAutoresizingMaskIntoConstraints = false

        [poNumberLabel, supplierLabel, statusBadgeLabel, dateLabel].forEach { card.addSubview($0) }

        NSLayoutConstraint.activate([
            poNumberLabel.topAnchor.constraint(equalTo: card.topAnchor, constant: 16),
            poNumberLabel.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 16),

            statusBadgeLabel.centerYAnchor.constraint(equalTo: poNumberLabel.centerYAnchor),
            statusBadgeLabel.leadingAnchor.constraint(equalTo: poNumberLabel.trailingAnchor, constant: 10),
            statusBadgeLabel.trailingAnchor.constraint(lessThanOrEqualTo: card.trailingAnchor, constant: -16),
            statusBadgeLabel.heightAnchor.constraint(equalToConstant: 24),

            supplierLabel.topAnchor.constraint(equalTo: poNumberLabel.bottomAnchor, constant: 4),
            supplierLabel.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 16),

            dateLabel.topAnchor.constraint(equalTo: supplierLabel.bottomAnchor, constant: 2),
            dateLabel.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 16),
            dateLabel.bottomAnchor.constraint(equalTo: card.bottomAnchor, constant: -16)
        ])
        return card
    }

    private func buildTotalRow() -> UIView {
        let row = UIView()
        row.translatesAutoresizingMaskIntoConstraints = false

        let lbl = UILabel()
        lbl.text = "Total Amount"
        lbl.font = .systemFont(ofSize: 15, weight: .medium)
        lbl.textColor = .secondaryLabel
        lbl.translatesAutoresizingMaskIntoConstraints = false

        let sep = UIView()
        sep.backgroundColor = .separator
        sep.translatesAutoresizingMaskIntoConstraints = false

        row.addSubview(lbl)
        row.addSubview(totalLabel)
        row.addSubview(sep)

        NSLayoutConstraint.activate([
            row.heightAnchor.constraint(greaterThanOrEqualToConstant: 52),
            lbl.leadingAnchor.constraint(equalTo: row.leadingAnchor, constant: 16),
            lbl.centerYAnchor.constraint(equalTo: row.centerYAnchor),
            totalLabel.trailingAnchor.constraint(equalTo: row.trailingAnchor, constant: -16),
            totalLabel.centerYAnchor.constraint(equalTo: row.centerYAnchor),
            sep.topAnchor.constraint(equalTo: row.topAnchor),
            sep.leadingAnchor.constraint(equalTo: row.leadingAnchor),
            sep.trailingAnchor.constraint(equalTo: row.trailingAnchor),
            sep.heightAnchor.constraint(equalToConstant: 0.5)
        ])
        return row
    }

    private func buildActionStack() -> UIView {
        let container = UIView()
        container.translatesAutoresizingMaskIntoConstraints = false

        let stack = UIStackView(arrangedSubviews: [submitButton, approveButton, receiveButton])
        stack.axis = .vertical
        stack.spacing = 12
        stack.translatesAutoresizingMaskIntoConstraints = false
        container.addSubview(stack)

        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: container.topAnchor, constant: 16),
            stack.leadingAnchor.constraint(equalTo: container.leadingAnchor, constant: 16),
            stack.trailingAnchor.constraint(equalTo: container.trailingAnchor, constant: -16),
            stack.bottomAnchor.constraint(equalTo: container.bottomAnchor, constant: -8)
        ])
        return container
    }

    private func makeSectionHeader(_ text: String) -> UIView {
        let v = UIView()
        v.backgroundColor = UIColor.secondarySystemBackground
        let l = UILabel()
        l.text = text.uppercased()
        l.font = .systemFont(ofSize: 12, weight: .semibold)
        l.textColor = .secondaryLabel
        l.translatesAutoresizingMaskIntoConstraints = false
        v.addSubview(l)
        NSLayoutConstraint.activate([
            l.leadingAnchor.constraint(equalTo: v.leadingAnchor, constant: 16),
            l.trailingAnchor.constraint(equalTo: v.trailingAnchor, constant: -16),
            l.topAnchor.constraint(equalTo: v.topAnchor, constant: 8),
            l.bottomAnchor.constraint(equalTo: v.bottomAnchor, constant: -8)
        ])
        return v
    }

    private func makeActionButton(_ title: String, style: Void = (), color: UIColor) -> UIButton {
        var config = UIButton.Configuration.filled()
        config.title = title
        config.baseBackgroundColor = color
        config.cornerStyle = .medium
        let b = UIButton(configuration: config)
        b.heightAnchor.constraint(greaterThanOrEqualToConstant: 48).isActive = true
        b.translatesAutoresizingMaskIntoConstraints = false
        return b
    }

    // MARK: Populate

    private func populateData() {
        guard isViewLoaded, let po = purchaseOrder else { return }

        title = po.poNumber.isEmpty ? "PO Detail" : po.poNumber
        poNumberLabel.text = po.poNumber.isEmpty ? "PO-\(po.id.prefix(8))" : po.poNumber
        supplierLabel.text = supplierName.isEmpty ? "Unknown Supplier" : supplierName

        let df = DateFormatter(); df.dateStyle = .medium; df.timeStyle = .none
        dateLabel.text = "Created \(df.string(from: po.createdAt))"

        configureStatusBadge(po.status)

        let f = NumberFormatter(); f.numberStyle = .currency
        totalLabel.text = f.string(from: NSNumber(value: po.totalAmount))

        // Action buttons visibility
        submitButton.isHidden = po.status != .draft
        approveButton.isHidden = po.status != .submitted
        receiveButton.isHidden = po.status != .approved

        submitButton.removeTarget(nil, action: nil, for: .allEvents)
        approveButton.removeTarget(nil, action: nil, for: .allEvents)
        receiveButton.removeTarget(nil, action: nil, for: .allEvents)

        submitButton.addTarget(self, action: #selector(submitTapped), for: .touchUpInside)
        approveButton.addTarget(self, action: #selector(approveTapped), for: .touchUpInside)
        receiveButton.addTarget(self, action: #selector(receiveTapped), for: .touchUpInside)

        // Table heights
        lineItemsTable.reloadData()
        let itemCount = po.lineItems.count
        lineItemsHeightConstraint.constant = CGFloat(itemCount) * 88

        historyTable.reloadData()
        let histCount = po.statusHistory.count
        historyHeightConstraint.constant = CGFloat(histCount) * 66
    }

    private func configureStatusBadge(_ status: POStatus) {
        switch status {
        case .draft:
            statusBadgeLabel.text = "  Draft  "
            statusBadgeLabel.textColor = .systemGray
            statusBadgeLabel.backgroundColor = UIColor.systemGray.withAlphaComponent(0.12)
        case .submitted:
            statusBadgeLabel.text = "  Submitted  "
            statusBadgeLabel.textColor = .systemBlue
            statusBadgeLabel.backgroundColor = UIColor.systemBlue.withAlphaComponent(0.12)
        case .approved:
            statusBadgeLabel.text = "  Approved  "
            statusBadgeLabel.textColor = .systemGreen
            statusBadgeLabel.backgroundColor = UIColor.systemGreen.withAlphaComponent(0.12)
        case .received:
            statusBadgeLabel.text = "  Received  "
            statusBadgeLabel.textColor = .systemTeal
            statusBadgeLabel.backgroundColor = UIColor.systemTeal.withAlphaComponent(0.12)
        case .closed:
            statusBadgeLabel.text = "  Closed  "
            statusBadgeLabel.textColor = .systemPurple
            statusBadgeLabel.backgroundColor = UIColor.systemPurple.withAlphaComponent(0.12)
        case .cancelled:
            statusBadgeLabel.text = "  Cancelled  "
            statusBadgeLabel.textColor = .systemRed
            statusBadgeLabel.backgroundColor = UIColor.systemRed.withAlphaComponent(0.12)
        }
    }

    // MARK: Actions

    @objc private func submitTapped() { onSubmit?() }
    @objc private func approveTapped() { onApprove?() }
    @objc private func receiveTapped() { onReceive?() }
}

// MARK: - UITableViewDataSource

extension PODetailViewController: UITableViewDataSource {

    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        guard let po = purchaseOrder else { return 0 }
        return tableView.tag == 1 ? po.lineItems.count : po.statusHistory.count
    }

    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        guard let po = purchaseOrder else { return UITableViewCell() }

        if tableView.tag == 1 {
            guard let cell = tableView.dequeueReusableCell(withIdentifier: LineItemCell.reuseID, for: indexPath) as? LineItemCell else {
                return UITableViewCell()
            }
            cell.configure(with: po.lineItems[indexPath.row])
            cell.selectionStyle = .none
            return cell
        } else {
            guard let cell = tableView.dequeueReusableCell(withIdentifier: StatusHistoryCell.reuseID, for: indexPath) as? StatusHistoryCell else {
                return UITableViewCell()
            }
            let isLast = indexPath.row == po.statusHistory.count - 1
            cell.configure(with: po.statusHistory[indexPath.row], isLast: isLast)
            return cell
        }
    }
}

// MARK: - UIButton.Configuration helper

private extension UIButton.Configuration {
    struct FilledConfiguration {}
}
