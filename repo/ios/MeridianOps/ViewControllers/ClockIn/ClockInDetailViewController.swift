import UIKit
import RealmSwift
import Foundation

// MARK: - ClockInDetailViewController

final class ClockInDetailViewController: UIViewController {

    // MARK: - Properties

    private let clockInId: String

    // MARK: - UI Elements — Scroll

    private let scrollView: UIScrollView = {
        let sv = UIScrollView()
        sv.translatesAutoresizingMaskIntoConstraints = false
        sv.alwaysBounceVertical = true
        return sv
    }()

    private let contentView: UIView = {
        let v = UIView()
        v.translatesAutoresizingMaskIntoConstraints = false
        return v
    }()

    private let mainStack: UIStackView = {
        let sv = UIStackView()
        sv.translatesAutoresizingMaskIntoConstraints = false
        sv.axis    = .vertical
        sv.spacing = 16
        return sv
    }()

    // Not-found fallback
    private let notFoundLabel: UILabel = {
        let lbl = UILabel()
        lbl.translatesAutoresizingMaskIntoConstraints = false
        lbl.text          = "Record not found."
        lbl.font          = UIFont.preferredFont(forTextStyle: .title3)
        lbl.textColor     = .secondaryLabel
        lbl.textAlignment = .center
        lbl.numberOfLines = 0
        lbl.isHidden      = true
        return lbl
    }()

    // MARK: - Init

    init(clockInId: String) {
        self.clockInId = clockInId
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    // MARK: - Lifecycle

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "Clock-In Detail"
        view.backgroundColor = .systemGroupedBackground
        setupLayout()
        loadData()
    }

    // MARK: - Layout

    private func setupLayout() {
        view.addSubview(scrollView)
        view.addSubview(notFoundLabel)
        scrollView.addSubview(contentView)
        contentView.addSubview(mainStack)

        NSLayoutConstraint.activate([
            scrollView.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            scrollView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            scrollView.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor),

            contentView.topAnchor.constraint(equalTo: scrollView.topAnchor),
            contentView.leadingAnchor.constraint(equalTo: scrollView.leadingAnchor),
            contentView.trailingAnchor.constraint(equalTo: scrollView.trailingAnchor),
            contentView.bottomAnchor.constraint(equalTo: scrollView.bottomAnchor),
            contentView.widthAnchor.constraint(equalTo: scrollView.widthAnchor),

            mainStack.topAnchor.constraint(equalTo: contentView.topAnchor, constant: 16),
            mainStack.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 16),
            mainStack.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -16),
            mainStack.bottomAnchor.constraint(equalTo: contentView.bottomAnchor, constant: -24),

            notFoundLabel.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            notFoundLabel.centerYAnchor.constraint(equalTo: view.centerYAnchor),
            notFoundLabel.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 32),
            notFoundLabel.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -32)
        ])
    }

    // MARK: - Data Loading

    private func loadData() {
        let realm = RealmManager.shared.realm
        guard let clockIn = realm.objects(ClockIn.self).filter("id == %@", clockInId).first else {
            scrollView.isHidden   = true
            notFoundLabel.isHidden = false
            return
        }
        populateUI(with: clockIn)
    }

    // MARK: - Populate UI

    private func populateUI(with clockIn: ClockIn) {
        // Date & Time
        let dateFormatter = DateFormatter()
        dateFormatter.dateStyle = .long
        dateFormatter.timeStyle = .medium
        let dateCard = makeInfoCard(
            title: "Date & Time",
            rows: [(label: "Submitted", value: dateFormatter.string(from: clockIn.submittedAt))]
        )
        mainStack.addArrangedSubview(dateCard)

        // Status
        let statusCard = makeStatusCard(status: clockIn.status)
        mainStack.addArrangedSubview(statusCard)

        // Risk Score
        let riskCard = makeRiskCard(riskLevel: clockIn.riskLevel)
        mainStack.addArrangedSubview(riskCard)

        // Anti-Fraud Checks
        let fraudCard = makeAntiFraudCard(clockIn: clockIn)
        mainStack.addArrangedSubview(fraudCard)

        // Location
        let lat = String(format: "%.6f", clockIn.latitude)
        let lon = String(format: "%.6f", clockIn.longitude)
        let locationCard = makeInfoCard(
            title: "Location",
            rows: [
                (label: "Latitude",  value: lat),
                (label: "Longitude", value: lon)
            ]
        )
        mainStack.addArrangedSubview(locationCard)

        // IP Address
        if !clockIn.deviceIP.isEmpty {
            let ipCard = makeInfoCard(
                title: "IP Address",
                rows: [(label: "IP", value: clockIn.deviceIP)]
            )
            mainStack.addArrangedSubview(ipCard)
        }

        // Notes
        if !clockIn.reviewNotes.isEmpty {
            let notesCard = makeNotesCard(notes: clockIn.reviewNotes)
            mainStack.addArrangedSubview(notesCard)
        }

        // Review Info
        if let reviewerId = clockIn.reviewerId, !reviewerId.isEmpty {
            let reviewDateStr: String
            if let reviewedAt = clockIn.reviewedAt {
                let fmt = DateFormatter()
                fmt.dateStyle = .medium
                fmt.timeStyle = .short
                reviewDateStr = fmt.string(from: reviewedAt)
            } else {
                reviewDateStr = "—"
            }
            let reviewCard = makeInfoCard(
                title: "Review Info",
                rows: [
                    (label: "Reviewer",      value: reviewerId),
                    (label: "Reviewed Date", value: reviewDateStr)
                ]
            )
            mainStack.addArrangedSubview(reviewCard)
        }
    }

    // MARK: - Card Factories

    /// Generic key-value info card.
    private func makeInfoCard(title: String, rows: [(label: String, value: String)]) -> UIView {
        let card = makeCardContainer()
        let stack = UIStackView()
        stack.translatesAutoresizingMaskIntoConstraints = false
        stack.axis    = .vertical
        stack.spacing = 10

        let sectionLabel = makeSectionLabel(title)
        stack.addArrangedSubview(sectionLabel)

        let divider = makeDivider()
        stack.addArrangedSubview(divider)

        for row in rows {
            let rowView = makeKeyValueRow(key: row.label, value: row.value)
            stack.addArrangedSubview(rowView)
        }

        embedInCard(stack, in: card)
        return card
    }

    /// Status card with colored badge.
    private func makeStatusCard(status: ClockInStatus) -> UIView {
        let card = makeCardContainer()
        let outerStack = UIStackView()
        outerStack.translatesAutoresizingMaskIntoConstraints = false
        outerStack.axis      = .vertical
        outerStack.spacing   = 10

        let sectionLabel = makeSectionLabel("Status")
        outerStack.addArrangedSubview(sectionLabel)
        outerStack.addArrangedSubview(makeDivider())

        let badge = UILabel()
        badge.translatesAutoresizingMaskIntoConstraints = false
        badge.font             = UIFont.systemFont(ofSize: 13, weight: .semibold)
        badge.textAlignment    = .center
        badge.layer.cornerRadius = 8
        badge.clipsToBounds    = true

        switch status {
        case .pending:
            badge.text            = "  Pending  "
            badge.textColor       = .systemOrange
            badge.backgroundColor = UIColor.systemOrange.withAlphaComponent(0.12)
        case .approved:
            badge.text            = "  Approved  "
            badge.textColor       = .systemGreen
            badge.backgroundColor = UIColor.systemGreen.withAlphaComponent(0.12)
        case .rejected:
            badge.text            = "  Rejected  "
            badge.textColor       = .systemRed
            badge.backgroundColor = UIColor.systemRed.withAlphaComponent(0.12)
        }

        let badgeRow = UIStackView(arrangedSubviews: [
            makeKeyLabel("Status"),
            badge
        ])
        badgeRow.axis      = .horizontal
        badgeRow.alignment = .center
        badgeRow.spacing   = 8
        badge.setContentHuggingPriority(.required, for: .horizontal)

        outerStack.addArrangedSubview(badgeRow)
        embedInCard(outerStack, in: card)
        return card
    }

    /// Risk level card with color-coded indicator.
    private func makeRiskCard(riskLevel: RiskLevel) -> UIView {
        let card = makeCardContainer()
        let stack = UIStackView()
        stack.translatesAutoresizingMaskIntoConstraints = false
        stack.axis    = .vertical
        stack.spacing = 10

        stack.addArrangedSubview(makeSectionLabel("Risk Score"))
        stack.addArrangedSubview(makeDivider())

        let riskBadge = RiskBadgeView()
        riskBadge.translatesAutoresizingMaskIntoConstraints = false
        switch riskLevel {
        case .low:    riskBadge.level = .low
        case .medium: riskBadge.level = .medium
        case .high:   riskBadge.level = .high
        }

        let row = UIStackView(arrangedSubviews: [makeKeyLabel("Level"), riskBadge])
        row.axis      = .horizontal
        row.alignment = .center
        row.spacing   = 8
        riskBadge.setContentHuggingPriority(.required, for: .horizontal)

        stack.addArrangedSubview(row)
        embedInCard(stack, in: card)
        return card
    }

    /// Anti-fraud checks card with pass/fail icons.
    private func makeAntiFraudCard(clockIn: ClockIn) -> UIView {
        let card = makeCardContainer()
        let stack = UIStackView()
        stack.translatesAutoresizingMaskIntoConstraints = false
        stack.axis    = .vertical
        stack.spacing = 10

        stack.addArrangedSubview(makeSectionLabel("Anti-Fraud Checks"))
        stack.addArrangedSubview(makeDivider())

        let checks: [(name: String, passed: Bool)] = [
            ("Geofence",           clockIn.geofenceResult),
            ("IP Allowlist",       clockIn.ipAllowlistResult),
            ("Time Drift",         !clockIn.timeDriftFlagged),
            ("Device Fingerprint", clockIn.fingerprintMatch)
        ]

        for check in checks {
            let row = makeFraudCheckRow(name: check.name, passed: check.passed)
            stack.addArrangedSubview(row)
        }

        embedInCard(stack, in: card)
        return card
    }

    /// Notes card with multi-line text.
    private func makeNotesCard(notes: String) -> UIView {
        let card = makeCardContainer()
        let stack = UIStackView()
        stack.translatesAutoresizingMaskIntoConstraints = false
        stack.axis    = .vertical
        stack.spacing = 10

        stack.addArrangedSubview(makeSectionLabel("Notes"))
        stack.addArrangedSubview(makeDivider())

        let notesLabel = UILabel()
        notesLabel.translatesAutoresizingMaskIntoConstraints = false
        notesLabel.font          = UIFont.preferredFont(forTextStyle: .body)
        notesLabel.textColor     = .label
        notesLabel.numberOfLines = 0
        notesLabel.text          = notes
        stack.addArrangedSubview(notesLabel)

        embedInCard(stack, in: card)
        return card
    }

    // MARK: - Reusable Sub-element Helpers

    private func makeCardContainer() -> UIView {
        let v = UIView()
        v.translatesAutoresizingMaskIntoConstraints = false
        v.backgroundColor     = .secondarySystemGroupedBackground
        v.layer.cornerRadius  = 12
        v.layer.masksToBounds = true
        return v
    }

    private func makeSectionLabel(_ text: String) -> UILabel {
        let lbl = UILabel()
        lbl.translatesAutoresizingMaskIntoConstraints = false
        lbl.text      = text
        lbl.font      = UIFont.systemFont(ofSize: 15, weight: .semibold)
        lbl.textColor = .label
        return lbl
    }

    private func makeDivider() -> UIView {
        let v = UIView()
        v.translatesAutoresizingMaskIntoConstraints = false
        v.backgroundColor = .separator
        v.heightAnchor.constraint(equalToConstant: 0.5).isActive = true
        return v
    }

    private func makeKeyLabel(_ text: String) -> UILabel {
        let lbl = UILabel()
        lbl.translatesAutoresizingMaskIntoConstraints = false
        lbl.text      = text
        lbl.font      = UIFont.preferredFont(forTextStyle: .subheadline)
        lbl.textColor = .secondaryLabel
        lbl.setContentHuggingPriority(.defaultLow, for: .horizontal)
        return lbl
    }

    private func makeValueLabel(_ text: String) -> UILabel {
        let lbl = UILabel()
        lbl.translatesAutoresizingMaskIntoConstraints = false
        lbl.text          = text
        lbl.font          = UIFont.preferredFont(forTextStyle: .subheadline)
        lbl.textColor     = .label
        lbl.textAlignment = .right
        lbl.numberOfLines = 0
        lbl.setContentHuggingPriority(.required, for: .horizontal)
        return lbl
    }

    private func makeKeyValueRow(key: String, value: String) -> UIView {
        let row = UIStackView(arrangedSubviews: [makeKeyLabel(key), makeValueLabel(value)])
        row.translatesAutoresizingMaskIntoConstraints = false
        row.axis      = .horizontal
        row.alignment = .center
        row.spacing   = 8
        return row
    }

    private func makeFraudCheckRow(name: String, passed: Bool) -> UIView {
        let iconView = UIImageView()
        iconView.translatesAutoresizingMaskIntoConstraints = false
        iconView.contentMode = .scaleAspectFit
        iconView.tintColor   = passed ? .systemGreen : .systemRed
        let symbolName       = passed ? "checkmark.circle.fill" : "xmark.circle.fill"
        let config           = UIImage.SymbolConfiguration(pointSize: 16, weight: .medium)
        iconView.image       = UIImage(systemName: symbolName, withConfiguration: config)
        NSLayoutConstraint.activate([
            iconView.widthAnchor.constraint(equalToConstant: 20),
            iconView.heightAnchor.constraint(equalToConstant: 20)
        ])

        let nameLabel = makeKeyLabel(name)

        let resultLabel = UILabel()
        resultLabel.translatesAutoresizingMaskIntoConstraints = false
        resultLabel.font          = UIFont.systemFont(ofSize: 13, weight: .medium)
        resultLabel.textColor     = passed ? .systemGreen : .systemRed
        resultLabel.text          = passed ? "Pass" : "Fail"
        resultLabel.textAlignment = .right
        resultLabel.setContentHuggingPriority(.required, for: .horizontal)

        let row = UIStackView(arrangedSubviews: [iconView, nameLabel, resultLabel])
        row.translatesAutoresizingMaskIntoConstraints = false
        row.axis      = .horizontal
        row.alignment = .center
        row.spacing   = 8
        return row
    }

    private func embedInCard(_ view: UIView, in card: UIView) {
        card.addSubview(view)
        NSLayoutConstraint.activate([
            view.topAnchor.constraint(equalTo: card.topAnchor, constant: 16),
            view.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 16),
            view.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -16),
            view.bottomAnchor.constraint(equalTo: card.bottomAnchor, constant: -16)
        ])
    }
}
