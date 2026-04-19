import UIKit
import RealmSwift
import Foundation

// MARK: - APSummaryCardView

private final class APSummaryCardView: UIView {

    // MARK: Subviews

    private let titleLabel: UILabel = {
        let l = UILabel()
        l.font = .systemFont(ofSize: 12, weight: .semibold)
        l.textColor = .secondaryLabel
        l.translatesAutoresizingMaskIntoConstraints = false
        return l
    }()

    private let primaryValueLabel: UILabel = {
        let l = UILabel()
        l.font = .monospacedDigitSystemFont(ofSize: 28, weight: .bold)
        l.textColor = .label
        l.adjustsFontSizeToFitWidth = true
        l.minimumScaleFactor = 0.6
        l.translatesAutoresizingMaskIntoConstraints = false
        return l
    }()

    private let secondaryValueLabel: UILabel = {
        let l = UILabel()
        l.font = .systemFont(ofSize: 14)
        l.textColor = .secondaryLabel
        l.translatesAutoresizingMaskIntoConstraints = false
        return l
    }()

    private let iconView: UIImageView = {
        let iv = UIImageView()
        iv.contentMode = .scaleAspectFit
        iv.tintColor = .systemBlue
        iv.translatesAutoresizingMaskIntoConstraints = false
        return iv
    }()

    private let accentBar: UIView = {
        let v = UIView()
        v.layer.cornerRadius = 2
        v.translatesAutoresizingMaskIntoConstraints = false
        return v
    }()

    // MARK: Init

    override init(frame: CGRect) {
        super.init(frame: frame)
        setupLayout()
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    // MARK: Layout

    private func setupLayout() {
        backgroundColor = .secondarySystemGroupedBackground
        layer.cornerRadius = 12
        layer.masksToBounds = true
        translatesAutoresizingMaskIntoConstraints = false

        addSubview(accentBar)
        addSubview(iconView)
        addSubview(titleLabel)
        addSubview(primaryValueLabel)
        addSubview(secondaryValueLabel)

        NSLayoutConstraint.activate([
            accentBar.topAnchor.constraint(equalTo: topAnchor),
            accentBar.leadingAnchor.constraint(equalTo: leadingAnchor),
            accentBar.trailingAnchor.constraint(equalTo: trailingAnchor),
            accentBar.heightAnchor.constraint(equalToConstant: 4),

            iconView.topAnchor.constraint(equalTo: accentBar.bottomAnchor, constant: 14),
            iconView.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 16),
            iconView.widthAnchor.constraint(equalToConstant: 24),
            iconView.heightAnchor.constraint(equalToConstant: 24),

            titleLabel.centerYAnchor.constraint(equalTo: iconView.centerYAnchor),
            titleLabel.leadingAnchor.constraint(equalTo: iconView.trailingAnchor, constant: 8),
            titleLabel.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -16),

            primaryValueLabel.topAnchor.constraint(equalTo: iconView.bottomAnchor, constant: 10),
            primaryValueLabel.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 16),
            primaryValueLabel.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -16),

            secondaryValueLabel.topAnchor.constraint(equalTo: primaryValueLabel.bottomAnchor, constant: 4),
            secondaryValueLabel.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 16),
            secondaryValueLabel.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -16),
            secondaryValueLabel.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -16)
        ])
    }

    // MARK: Configure

    func configure(
        title: String,
        primaryValue: String,
        secondaryValue: String,
        symbolName: String,
        accentColor: UIColor
    ) {
        titleLabel.text = title.uppercased()
        primaryValueLabel.text = primaryValue
        secondaryValueLabel.text = secondaryValue
        iconView.image = UIImage(systemName: symbolName)
        iconView.tintColor = accentColor
        accentBar.backgroundColor = accentColor
    }
}

// MARK: - APReportViewController

final class APReportViewController: UIViewController {

    // MARK: Metrics model

    private struct APMetrics {
        var outstandingPOCount: Int = 0
        var outstandingPOTotal: Double = 0
        var pendingReceivingCount: Int = 0
        var openReturnsCount: Int = 0
        var openReturnsTotal: Double = 0
        var creditMemosCount: Int = 0
        var creditMemosTotal: Double = 0
    }

    private var metrics = APMetrics()

    // MARK: Subviews

    private let scrollView: UIScrollView = {
        let sv = UIScrollView()
        sv.alwaysBounceVertical = true
        sv.translatesAutoresizingMaskIntoConstraints = false
        return sv
    }()

    private let contentView: UIView = {
        let v = UIView()
        v.translatesAutoresizingMaskIntoConstraints = false
        return v
    }()

    private let cardStack: UIStackView = {
        let sv = UIStackView()
        sv.axis = .vertical
        sv.spacing = 14
        sv.translatesAutoresizingMaskIntoConstraints = false
        return sv
    }()

    private let outstandingPOsCard = APSummaryCardView()
    private let pendingReceivingCard = APSummaryCardView()
    private let openReturnsCard = APSummaryCardView()
    private let creditMemosCard = APSummaryCardView()

    private let lastUpdatedLabel: UILabel = {
        let l = UILabel()
        l.font = .systemFont(ofSize: 12)
        l.textColor = .tertiaryLabel
        l.textAlignment = .right
        l.translatesAutoresizingMaskIntoConstraints = false
        return l
    }()

    private let loadingIndicator: UIActivityIndicatorView = {
        let ai = UIActivityIndicatorView(style: .medium)
        ai.hidesWhenStopped = true
        ai.translatesAutoresizingMaskIntoConstraints = false
        return ai
    }()

    // MARK: Init

    init() {
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    // MARK: Lifecycle

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "Accounts Payable"
        view.backgroundColor = .systemGroupedBackground
        setupUI()
        loadData()
    }

    // MARK: Setup

    private func setupUI() {
        // Navigation bar buttons
        let exportButton = UIBarButtonItem(
            image: UIImage(systemName: "square.and.arrow.up"),
            style: .plain,
            target: self,
            action: #selector(exportTapped)
        )
        let refreshButton = UIBarButtonItem(
            barButtonSystemItem: .refresh,
            target: self,
            action: #selector(refreshTapped)
        )
        navigationItem.rightBarButtonItems = [exportButton, refreshButton]

        // Hierarchy
        view.addSubview(scrollView)
        scrollView.addSubview(contentView)
        contentView.addSubview(lastUpdatedLabel)
        contentView.addSubview(cardStack)
        view.addSubview(loadingIndicator)

        // Add header label
        let headerLabel = makeSectionHeader("Procurement Summary")
        cardStack.addArrangedSubview(headerLabel)
        cardStack.addArrangedSubview(outstandingPOsCard)
        cardStack.addArrangedSubview(pendingReceivingCard)

        let returnsHeader = makeSectionHeader("Returns & Credits")
        cardStack.addArrangedSubview(returnsHeader)
        cardStack.addArrangedSubview(openReturnsCard)
        cardStack.addArrangedSubview(creditMemosCard)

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

            lastUpdatedLabel.topAnchor.constraint(equalTo: contentView.topAnchor, constant: 12),
            lastUpdatedLabel.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -16),

            cardStack.topAnchor.constraint(equalTo: lastUpdatedLabel.bottomAnchor, constant: 8),
            cardStack.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 16),
            cardStack.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -16),
            cardStack.bottomAnchor.constraint(equalTo: contentView.bottomAnchor, constant: -24),

            loadingIndicator.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            loadingIndicator.centerYAnchor.constraint(equalTo: view.centerYAnchor)
        ])
    }

    private func makeSectionHeader(_ text: String) -> UIView {
        let container = UIView()
        container.translatesAutoresizingMaskIntoConstraints = false

        let label = UILabel()
        label.text = text
        label.font = .systemFont(ofSize: 18, weight: .bold)
        label.textColor = .label
        label.translatesAutoresizingMaskIntoConstraints = false
        container.addSubview(label)

        NSLayoutConstraint.activate([
            label.topAnchor.constraint(equalTo: container.topAnchor, constant: 8),
            label.leadingAnchor.constraint(equalTo: container.leadingAnchor),
            label.trailingAnchor.constraint(equalTo: container.trailingAnchor),
            label.bottomAnchor.constraint(equalTo: container.bottomAnchor)
        ])
        return container
    }

    // MARK: Data

    private func loadData() {
        loadingIndicator.startAnimating()

        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            guard let self = self else { return }
            let m = self.computeMetrics()
            DispatchQueue.main.async {
                self.metrics = m
                self.loadingIndicator.stopAnimating()
                self.applyMetrics()
                self.updateTimestamp()
            }
        }
    }

    private func computeMetrics() -> APMetrics {
        let realm = RealmManager.shared.realm
        var m = APMetrics()

        // Outstanding POs: approved (not yet received) + submitted
        let outstandingStatuses = [POStatus.approved.rawValue, POStatus.submitted.rawValue]
        let outstandingPOs = realm.objects(PurchaseOrder.self)
            .filter("status IN %@", outstandingStatuses)
        m.outstandingPOCount = outstandingPOs.count
        m.outstandingPOTotal = outstandingPOs.sum(ofProperty: "totalAmount")

        // Pending Receiving: approved POs that have no receiving record yet
        let approvedPOs = realm.objects(PurchaseOrder.self)
            .filter("status == %@", POStatus.approved.rawValue)
        var pendingCount = 0
        for po in approvedPOs {
            let hasRecord = realm.objects(ReceivingRecord.self)
                .filter("purchaseOrderId == %@", po.id)
                .count > 0
            if !hasRecord { pendingCount += 1 }
        }
        m.pendingReceivingCount = pendingCount

        // Open Returns: pending + approved (not yet processed)
        let openReturnStatuses = [ReturnStatus.pending.rawValue, ReturnStatus.approved.rawValue]
        let openReturns = realm.objects(PurchaseReturn.self)
            .filter("status IN %@", openReturnStatuses)
        m.openReturnsCount = openReturns.count
        m.openReturnsTotal = openReturns.sum(ofProperty: "totalReturnAmount")

        // Credit Memos
        let creditMemos = realm.objects(CreditMemo.self)
        m.creditMemosCount = creditMemos.count
        m.creditMemosTotal = creditMemos.sum(ofProperty: "amount")

        return m
    }

    private func applyMetrics() {
        let nf = NumberFormatter()
        nf.numberStyle = .currency

        outstandingPOsCard.configure(
            title: "Outstanding POs",
            primaryValue: "\(metrics.outstandingPOCount)",
            secondaryValue: "Total value: \(nf.string(from: NSNumber(value: metrics.outstandingPOTotal)) ?? "$0.00")",
            symbolName: "doc.text.fill",
            accentColor: .systemBlue
        )

        pendingReceivingCard.configure(
            title: "Pending Receiving",
            primaryValue: "\(metrics.pendingReceivingCount)",
            secondaryValue: "Approved POs awaiting goods receipt",
            symbolName: "shippingbox.fill",
            accentColor: .systemOrange
        )

        openReturnsCard.configure(
            title: "Open Returns",
            primaryValue: "\(metrics.openReturnsCount)",
            secondaryValue: "Total value: \(nf.string(from: NSNumber(value: metrics.openReturnsTotal)) ?? "$0.00")",
            symbolName: "arrow.uturn.backward.circle.fill",
            accentColor: .systemRed
        )

        creditMemosCard.configure(
            title: "Credit Memos Issued",
            primaryValue: "\(metrics.creditMemosCount)",
            secondaryValue: "Total amount: \(nf.string(from: NSNumber(value: metrics.creditMemosTotal)) ?? "$0.00")",
            symbolName: "creditcard.fill",
            accentColor: .systemGreen
        )
    }

    private func updateTimestamp() {
        let df = DateFormatter()
        df.dateStyle = .none
        df.timeStyle = .medium
        lastUpdatedLabel.text = "Updated \(df.string(from: Date()))"
    }

    // MARK: Actions

    @objc private func refreshTapped() {
        loadData()
    }

    @objc private func exportTapped() {
        let nf = NumberFormatter()
        nf.numberStyle = .currency

        let df = DateFormatter()
        df.dateStyle = .medium
        df.timeStyle = .short

        let summary = """
MeridianOps — Accounts Payable Report
Generated: \(df.string(from: Date()))
========================================

PROCUREMENT SUMMARY
-------------------
Outstanding POs:        \(metrics.outstandingPOCount)
  Total Value:          \(nf.string(from: NSNumber(value: metrics.outstandingPOTotal)) ?? "$0.00")

Pending Receiving:      \(metrics.pendingReceivingCount)
  (Approved POs awaiting goods receipt)

RETURNS & CREDITS
-----------------
Open Returns:           \(metrics.openReturnsCount)
  Total Value:          \(nf.string(from: NSNumber(value: metrics.openReturnsTotal)) ?? "$0.00")

Credit Memos Issued:    \(metrics.creditMemosCount)
  Total Amount:         \(nf.string(from: NSNumber(value: metrics.creditMemosTotal)) ?? "$0.00")
"""

        let activityVC = UIActivityViewController(
            activityItems: [summary],
            applicationActivities: nil
        )
        if let popover = activityVC.popoverPresentationController {
            popover.barButtonItem = navigationItem.rightBarButtonItems?.first
        }
        present(activityVC, animated: true)
    }
}
