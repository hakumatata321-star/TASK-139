import UIKit
import RxSwift
import RxCocoa

// MARK: - POSummaryCell (used in recent POs table)

private final class POSummaryCell: UITableViewCell {

    static let reuseID = "POSummaryCell"

    private let poNumberLabel: UILabel = {
        let l = UILabel()
        l.font = .systemFont(ofSize: 14, weight: .semibold)
        l.textColor = .label
        l.translatesAutoresizingMaskIntoConstraints = false
        return l
    }()

    private let totalLabel: UILabel = {
        let l = UILabel()
        l.font = .systemFont(ofSize: 14)
        l.textColor = .secondaryLabel
        l.textAlignment = .right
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
        [poNumberLabel, totalLabel, dateLabel, statusBadge].forEach { contentView.addSubview($0) }

        NSLayoutConstraint.activate([
            poNumberLabel.topAnchor.constraint(equalTo: contentView.topAnchor, constant: 10),
            poNumberLabel.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 16),

            totalLabel.centerYAnchor.constraint(equalTo: poNumberLabel.centerYAnchor),
            totalLabel.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -16),

            statusBadge.topAnchor.constraint(equalTo: poNumberLabel.bottomAnchor, constant: 4),
            statusBadge.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 16),
            statusBadge.heightAnchor.constraint(equalToConstant: 20),
            statusBadge.widthAnchor.constraint(greaterThanOrEqualToConstant: 60),

            dateLabel.centerYAnchor.constraint(equalTo: statusBadge.centerYAnchor),
            dateLabel.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -16),
            dateLabel.bottomAnchor.constraint(equalTo: contentView.bottomAnchor, constant: -10)
        ])
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func configure(with po: PurchaseOrder) {
        poNumberLabel.text = po.poNumber.isEmpty ? "PO-\(po.id.prefix(8))" : po.poNumber

        let formatter = NumberFormatter()
        formatter.numberStyle = .currency
        totalLabel.text = formatter.string(from: NSNumber(value: po.totalAmount))

        let df = DateFormatter()
        df.dateStyle = .medium
        df.timeStyle = .none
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

// MARK: - CreditHistoryCell

private final class CreditHistoryCell: UITableViewCell {

    static let reuseID = "CreditHistoryCell"

    private let dateLabel: UILabel = {
        let l = UILabel()
        l.font = .systemFont(ofSize: 12)
        l.textColor = .secondaryLabel
        l.translatesAutoresizingMaskIntoConstraints = false
        return l
    }()

    private let amountLabel: UILabel = {
        let l = UILabel()
        l.font = .systemFont(ofSize: 14, weight: .semibold)
        l.textColor = .label
        l.translatesAutoresizingMaskIntoConstraints = false
        return l
    }()

    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: style, reuseIdentifier: reuseIdentifier)
        [dateLabel, amountLabel].forEach { contentView.addSubview($0) }
        NSLayoutConstraint.activate([
            dateLabel.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 16),
            dateLabel.centerYAnchor.constraint(equalTo: contentView.centerYAnchor),
            amountLabel.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -16),
            amountLabel.centerYAnchor.constraint(equalTo: contentView.centerYAnchor),
            contentView.heightAnchor.constraint(greaterThanOrEqualToConstant: 44)
        ])
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func configure(date: Date, amount: Double) {
        let df = DateFormatter(); df.dateStyle = .medium; df.timeStyle = .short
        dateLabel.text = df.string(from: date)
        let f = NumberFormatter(); f.numberStyle = .currency
        amountLabel.text = f.string(from: NSNumber(value: amount))
    }
}

// MARK: - SupplierDetailViewController

final class SupplierDetailViewController: UIViewController {

    // MARK: Data

    var supplier: Supplier? { didSet { populateData() } }
    var recentPOs: [PurchaseOrder] = [] { didSet { posTableView.reloadData() } }
    /// (date, newLimit) tuples representing credit change history
    var creditHistory: [(Date, Double)] = [] { didSet { creditHistoryTableView.reloadData() } }

    var onChangeLimitTapped: (() -> Void)?
    var onPOListTapped: ((String) -> Void)?

    // MARK: Scroll view / container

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

    // MARK: Section: Identity

    private func makeSectionHeader(_ title: String) -> UIView {
        let v = UIView()
        v.backgroundColor = UIColor.secondarySystemBackground
        let l = UILabel()
        l.text = title.uppercased()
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

    private func makeDetailRow(label: String, valueView: UIView) -> UIView {
        let row = UIView()
        row.translatesAutoresizingMaskIntoConstraints = false

        let labelView = UILabel()
        labelView.text = label
        labelView.font = .systemFont(ofSize: 14)
        labelView.textColor = .secondaryLabel
        labelView.translatesAutoresizingMaskIntoConstraints = false
        labelView.setContentHuggingPriority(.defaultHigh, for: .horizontal)

        valueView.translatesAutoresizingMaskIntoConstraints = false

        let separator = UIView()
        separator.backgroundColor = .separator
        separator.translatesAutoresizingMaskIntoConstraints = false

        row.addSubview(labelView)
        row.addSubview(valueView)
        row.addSubview(separator)

        NSLayoutConstraint.activate([
            labelView.leadingAnchor.constraint(equalTo: row.leadingAnchor, constant: 16),
            labelView.topAnchor.constraint(equalTo: row.topAnchor, constant: 12),
            labelView.bottomAnchor.constraint(lessThanOrEqualTo: row.bottomAnchor, constant: -12),
            labelView.widthAnchor.constraint(equalToConstant: 130),

            valueView.leadingAnchor.constraint(equalTo: labelView.trailingAnchor, constant: 8),
            valueView.trailingAnchor.constraint(equalTo: row.trailingAnchor, constant: -16),
            valueView.centerYAnchor.constraint(equalTo: labelView.centerYAnchor),

            separator.leadingAnchor.constraint(equalTo: row.leadingAnchor, constant: 16),
            separator.trailingAnchor.constraint(equalTo: row.trailingAnchor),
            separator.bottomAnchor.constraint(equalTo: row.bottomAnchor),
            separator.heightAnchor.constraint(equalToConstant: 0.5),

            row.heightAnchor.constraint(greaterThanOrEqualToConstant: 44)
        ])
        return row
    }

    private func makeValueLabel(_ text: String = "") -> UILabel {
        let l = UILabel()
        l.text = text
        l.font = .systemFont(ofSize: 15)
        l.textColor = .label
        l.numberOfLines = 0
        l.textAlignment = .right
        return l
    }

    // MARK: Detail labels

    private let nameValueLabel = UILabel()
    private let contactValueLabel = UILabel()
    private let emailValueLabel = UILabel()
    private let phoneValueLabel = UILabel()
    private let addressValueLabel = UILabel()
    private let paymentTermsValueLabel = UILabel()
    private let creditLimitValueLabel = UILabel()
    private let outstandingValueLabel = UILabel()
    private let statusValueLabel = UILabel()

    private lazy var changeLimitButton: UIButton = {
        var config = UIButton.Configuration.tinted()
        config.title = "Change Limit"
        config.image = UIImage(systemName: "pencil")
        config.imagePadding = 4
        config.cornerStyle = .medium
        let b = UIButton(configuration: config)
        b.translatesAutoresizingMaskIntoConstraints = false
        b.addTarget(self, action: #selector(changeLimitTapped), for: .touchUpInside)
        return b
    }()

    // MARK: Credit limit row (special)

    private lazy var creditLimitRow: UIView = {
        let row = UIView()
        row.translatesAutoresizingMaskIntoConstraints = false

        let labelView = UILabel()
        labelView.text = "Credit Limit"
        labelView.font = .systemFont(ofSize: 14)
        labelView.textColor = .secondaryLabel
        labelView.translatesAutoresizingMaskIntoConstraints = false
        labelView.setContentHuggingPriority(.defaultHigh, for: .horizontal)

        creditLimitValueLabel.font = .systemFont(ofSize: 15, weight: .semibold)
        creditLimitValueLabel.textColor = .label
        creditLimitValueLabel.textAlignment = .right
        creditLimitValueLabel.translatesAutoresizingMaskIntoConstraints = false

        changeLimitButton.translatesAutoresizingMaskIntoConstraints = false

        let separator = UIView()
        separator.backgroundColor = .separator
        separator.translatesAutoresizingMaskIntoConstraints = false

        row.addSubview(labelView)
        row.addSubview(creditLimitValueLabel)
        row.addSubview(changeLimitButton)
        row.addSubview(separator)

        NSLayoutConstraint.activate([
            labelView.leadingAnchor.constraint(equalTo: row.leadingAnchor, constant: 16),
            labelView.centerYAnchor.constraint(equalTo: row.centerYAnchor),
            labelView.widthAnchor.constraint(equalToConstant: 130),

            changeLimitButton.trailingAnchor.constraint(equalTo: row.trailingAnchor, constant: -16),
            changeLimitButton.centerYAnchor.constraint(equalTo: row.centerYAnchor),
            changeLimitButton.heightAnchor.constraint(greaterThanOrEqualToConstant: 44),

            creditLimitValueLabel.leadingAnchor.constraint(equalTo: labelView.trailingAnchor, constant: 8),
            creditLimitValueLabel.trailingAnchor.constraint(equalTo: changeLimitButton.leadingAnchor, constant: -8),
            creditLimitValueLabel.centerYAnchor.constraint(equalTo: row.centerYAnchor),

            separator.leadingAnchor.constraint(equalTo: row.leadingAnchor, constant: 16),
            separator.trailingAnchor.constraint(equalTo: row.trailingAnchor),
            separator.bottomAnchor.constraint(equalTo: row.bottomAnchor),
            separator.heightAnchor.constraint(equalToConstant: 0.5),

            row.heightAnchor.constraint(greaterThanOrEqualToConstant: 56)
        ])
        return row
    }()

    // MARK: POs table

    private lazy var posTableView: UITableView = {
        let tv = UITableView()
        tv.register(POSummaryCell.self, forCellReuseIdentifier: POSummaryCell.reuseID)
        tv.rowHeight = UITableView.automaticDimension
        tv.estimatedRowHeight = 60
        tv.isScrollEnabled = false
        tv.translatesAutoresizingMaskIntoConstraints = false
        tv.dataSource = self
        tv.delegate = self
        tv.tag = 1
        return tv
    }()

    private var posTableHeightConstraint: NSLayoutConstraint!

    // MARK: Credit history table

    private lazy var creditHistoryTableView: UITableView = {
        let tv = UITableView()
        tv.register(CreditHistoryCell.self, forCellReuseIdentifier: CreditHistoryCell.reuseID)
        tv.rowHeight = 44
        tv.isScrollEnabled = false
        tv.translatesAutoresizingMaskIntoConstraints = false
        tv.dataSource = self
        tv.delegate = self
        tv.tag = 2
        return tv
    }()

    private var creditHistoryHeightConstraint: NSLayoutConstraint!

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
        title = "Supplier Detail"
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
        // MARK: Supplier Info Section
        contentStack.addArrangedSubview(makeSectionHeader("Supplier Information"))

        for (label, valueLabel) in [
            ("Name", nameValueLabel),
            ("Status", statusValueLabel),
            ("Contact", contactValueLabel),
            ("Email", emailValueLabel),
            ("Phone", phoneValueLabel),
            ("Address", addressValueLabel),
            ("Payment Terms", paymentTermsValueLabel)
        ] {
            styleValueLabel(valueLabel)
            contentStack.addArrangedSubview(makeDetailRow(label: label, valueView: valueLabel))
        }

        // MARK: Credit Section
        contentStack.addArrangedSubview(makeSectionHeader("Credit"))
        contentStack.addArrangedSubview(creditLimitRow)

        styleValueLabel(outstandingValueLabel)
        contentStack.addArrangedSubview(makeDetailRow(label: "Outstanding", valueView: outstandingValueLabel))

        // MARK: Recent POs Section
        contentStack.addArrangedSubview(makeSectionHeader("Recent Purchase Orders"))

        posTableHeightConstraint = posTableView.heightAnchor.constraint(equalToConstant: 0)
        posTableHeightConstraint.isActive = true
        contentStack.addArrangedSubview(posTableView)

        // MARK: Credit History Section
        contentStack.addArrangedSubview(makeSectionHeader("Credit Limit History"))

        creditHistoryHeightConstraint = creditHistoryTableView.heightAnchor.constraint(equalToConstant: 0)
        creditHistoryHeightConstraint.isActive = true
        contentStack.addArrangedSubview(creditHistoryTableView)

        // Bottom padding
        let spacer = UIView()
        spacer.translatesAutoresizingMaskIntoConstraints = false
        spacer.heightAnchor.constraint(equalToConstant: 32).isActive = true
        contentStack.addArrangedSubview(spacer)
    }

    private func styleValueLabel(_ label: UILabel) {
        label.font = .systemFont(ofSize: 15)
        label.textColor = .label
        label.numberOfLines = 0
        label.textAlignment = .right
    }

    // MARK: Populate

    private func populateData() {
        guard isViewLoaded, let s = supplier else { return }

        nameValueLabel.text = s.name
        contactValueLabel.text = s.contactName.isEmpty ? "—" : s.contactName
        emailValueLabel.text = maskEmail(s.encryptedEmail)
        phoneValueLabel.text = maskPhone(s.encryptedPhone)
        addressValueLabel.text = s.address.isEmpty ? "—" : s.address

        switch s.paymentTerms {
        case .net15: paymentTermsValueLabel.text = "Net 15"
        case .net30: paymentTermsValueLabel.text = "Net 30"
        case .net45: paymentTermsValueLabel.text = "Net 45"
        }

        let f = NumberFormatter(); f.numberStyle = .currency
        creditLimitValueLabel.text = f.string(from: NSNumber(value: s.creditLimit))
        outstandingValueLabel.text = f.string(from: NSNumber(value: s.outstandingBalance))

        switch s.status {
        case .active:
            statusValueLabel.text = "Active"
            statusValueLabel.textColor = .systemGreen
        case .inactive:
            statusValueLabel.text = "Inactive"
            statusValueLabel.textColor = .systemGray
        case .suspended:
            statusValueLabel.text = "Suspended"
            statusValueLabel.textColor = .systemRed
        }

        title = s.name

        updateTableHeights()
    }

    private func updateTableHeights() {
        posTableView.reloadData()
        posTableView.layoutIfNeeded()
        let posH = max(0, CGFloat(recentPOs.count) * 66)
        posTableHeightConstraint.constant = posH

        creditHistoryTableView.reloadData()
        let histH = CGFloat(creditHistory.count) * 44
        creditHistoryHeightConstraint.constant = histH
    }

    private func maskEmail(_ raw: String) -> String {
        // Raw may be ciphertext — show masked placeholder
        guard !raw.isEmpty else { return "—" }
        // If it looks like an email (contains @), mask it
        if raw.contains("@") {
            let parts = raw.split(separator: "@")
            let user = parts.first.map { String($0) } ?? ""
            let domain = parts.dropFirst().joined(separator: "@")
            let masked = String(user.prefix(2)) + String(repeating: "*", count: max(0, user.count - 2))
            return "\(masked)@\(domain)"
        }
        return "••••••••"
    }

    private func maskPhone(_ raw: String) -> String {
        guard !raw.isEmpty else { return "—" }
        let digits = raw.filter { $0.isNumber }
        guard digits.count >= 4 else { return "••••••••" }
        return "•••-•••-" + String(digits.suffix(4))
    }

    // MARK: Actions

    @objc private func changeLimitTapped() {
        onChangeLimitTapped?()
    }
}

// MARK: - UITableViewDataSource & Delegate

extension SupplierDetailViewController: UITableViewDataSource, UITableViewDelegate {

    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        tableView.tag == 1 ? recentPOs.count : creditHistory.count
    }

    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        if tableView.tag == 1 {
            guard let cell = tableView.dequeueReusableCell(withIdentifier: POSummaryCell.reuseID, for: indexPath) as? POSummaryCell else {
                return UITableViewCell()
            }
            cell.configure(with: recentPOs[indexPath.row])
            cell.accessoryType = .disclosureIndicator
            return cell
        } else {
            guard let cell = tableView.dequeueReusableCell(withIdentifier: CreditHistoryCell.reuseID, for: indexPath) as? CreditHistoryCell else {
                return UITableViewCell()
            }
            let entry = creditHistory[indexPath.row]
            cell.configure(date: entry.0, amount: entry.1)
            return cell
        }
    }

    func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
    }
}
