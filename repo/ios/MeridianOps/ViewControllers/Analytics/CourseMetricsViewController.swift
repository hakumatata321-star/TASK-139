import UIKit
import RealmSwift
import Foundation

// MARK: - CourseMetricsViewController

final class CourseMetricsViewController: UIViewController {

    // MARK: - Properties

    private let courseId: String

    // Loaded data — kept as plain values to avoid threading with Realm live objects
    private var recentEvents: [EventDisplayItem] = []

    private struct EventDisplayItem {
        let eventType: String
        let userId: String
        let date: Date
    }

    // MARK: - UI Elements — Scroll + table hybrid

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

    private let topStack: UIStackView = {
        let sv = UIStackView()
        sv.translatesAutoresizingMaskIntoConstraints = false
        sv.axis    = .vertical
        sv.spacing = 16
        return sv
    }()

    private let activityTableView: UITableView = {
        let tv = UITableView(frame: .zero, style: .plain)
        tv.translatesAutoresizingMaskIntoConstraints = false
        tv.isScrollEnabled        = false
        tv.estimatedRowHeight     = 56
        tv.rowHeight              = UITableView.automaticDimension
        tv.backgroundColor        = .secondarySystemGroupedBackground
        tv.layer.cornerRadius     = 12
        tv.layer.masksToBounds    = true
        tv.separatorInset         = UIEdgeInsets(top: 0, left: 16, bottom: 0, right: 0)
        tv.register(EventCell.self, forCellReuseIdentifier: EventCell.reuseID)
        return tv
    }()

    private let tableHeightConstraint: NSLayoutConstraint = NSLayoutConstraint()

    // MARK: - Init

    init(courseId: String) {
        self.courseId = courseId
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    // MARK: - Lifecycle

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "Course Metrics"
        view.backgroundColor = .systemGroupedBackground
        activityTableView.dataSource = self
        activityTableView.delegate   = self
        setupLayout()
        loadData()
    }

    // MARK: - Layout

    private func setupLayout() {
        view.addSubview(scrollView)
        scrollView.addSubview(contentView)
        contentView.addSubview(topStack)
        contentView.addSubview(activityTableView)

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

            topStack.topAnchor.constraint(equalTo: contentView.topAnchor, constant: 16),
            topStack.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 16),
            topStack.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -16),

            activityTableView.topAnchor.constraint(equalTo: topStack.bottomAnchor, constant: 16),
            activityTableView.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 16),
            activityTableView.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -16),
            activityTableView.bottomAnchor.constraint(equalTo: contentView.bottomAnchor, constant: -24),
            activityTableView.heightAnchor.constraint(equalToConstant: 300)
        ])
    }

    // MARK: - Data Loading

    private func loadData() {
        let realm = RealmManager.shared.realm

        // Fetch course
        let course = realm.objects(Course.self).filter("id == %@", courseId).first

        // Fetch all events for this course, most recent first
        let allEvents = Array(
            realm.objects(AnalyticsEvent.self)
                .filter("courseId == %@", courseId)
                .sorted(byKeyPath: "recordedAt", ascending: false)
        )

        // Compute engagement metrics
        let viewEvents     = allEvents.filter { $0.eventType == "course_view" }
        let completeEvents = allEvents.filter { $0.eventType == "course_complete" }
        let totalViews       = viewEvents.count
        let totalCompletions = completeEvents.count

        let viewerIds    = Set(viewEvents.map { $0.userId })
        let completerIds = Set(completeEvents.map { $0.userId })
        let completionRate: Double = viewerIds.isEmpty
            ? 0.0
            : Double(viewerIds.intersection(completerIds).count) / Double(viewerIds.count)

        // Snapshot last 20 events for the table (detach from Realm live results)
        recentEvents = allEvents.prefix(20).map {
            EventDisplayItem(eventType: $0.eventType, userId: $0.userId, date: $0.recordedAt)
        }

        // Build cards
        if let course = course {
            let courseInfoCard = makeCourseInfoCard(course: course)
            topStack.addArrangedSubview(courseInfoCard)
        } else {
            let missingCard = makeMissingCourseCard()
            topStack.addArrangedSubview(missingCard)
        }

        let engagementCard = makeEngagementCard(
            views: totalViews,
            completions: totalCompletions,
            completionRate: completionRate
        )
        topStack.addArrangedSubview(engagementCard)

        // Recent activity header (sits above the table, inside topStack)
        let activityHeader = makeSectionLabel("Recent Activity")
        topStack.addArrangedSubview(activityHeader)

        activityTableView.reloadData()
        updateTableHeight()
    }

    // MARK: - Table Height

    private func updateTableHeight() {
        activityTableView.layoutIfNeeded()
        let contentHeight  = activityTableView.contentSize.height
        let desiredHeight  = max(contentHeight, 60)
        // Find and deactivate the existing fixed height constraint, then re-add
        let existing = activityTableView.constraints.filter { $0.firstAttribute == .height }
        NSLayoutConstraint.deactivate(existing)
        activityTableView.heightAnchor.constraint(equalToConstant: desiredHeight).isActive = true
    }

    // MARK: - Card Factories

    private func makeCourseInfoCard(course: Course) -> UIView {
        let chapterCount = course.chapters.count

        let statusText: String
        let statusColor: UIColor
        switch course.status {
        case .draft:
            statusText  = "Draft"
            statusColor = .systemOrange
        case .published:
            statusText  = "Published"
            statusColor = .systemGreen
        case .archived:
            statusText  = "Archived"
            statusColor = .systemGray
        }

        let card  = makeCardContainer()
        let stack = UIStackView()
        stack.translatesAutoresizingMaskIntoConstraints = false
        stack.axis    = .vertical
        stack.spacing = 10

        stack.addArrangedSubview(makeSectionLabel("Course Info"))
        stack.addArrangedSubview(makeDivider())

        // Title row
        let titleRow = makeKeyValueRow(key: "Title", value: course.title)
        stack.addArrangedSubview(titleRow)

        // Status row with badge
        let statusBadge = UILabel()
        statusBadge.translatesAutoresizingMaskIntoConstraints = false
        statusBadge.text             = "  \(statusText)  "
        statusBadge.font             = UIFont.systemFont(ofSize: 11, weight: .semibold)
        statusBadge.textColor        = statusColor
        statusBadge.backgroundColor  = statusColor.withAlphaComponent(0.12)
        statusBadge.textAlignment    = .center
        statusBadge.layer.cornerRadius = 6
        statusBadge.clipsToBounds    = true
        statusBadge.setContentHuggingPriority(.required, for: .horizontal)

        let statusRow = UIStackView(arrangedSubviews: [makeKeyLabel("Status"), statusBadge])
        statusRow.translatesAutoresizingMaskIntoConstraints = false
        statusRow.axis      = .horizontal
        statusRow.alignment = .center
        statusRow.spacing   = 8
        stack.addArrangedSubview(statusRow)

        // Chapters count row
        let chaptersRow = makeKeyValueRow(
            key:   "Chapters",
            value: "\(chapterCount) chapter\(chapterCount == 1 ? "" : "s")"
        )
        stack.addArrangedSubview(chaptersRow)

        embedInCard(stack, in: card)
        return card
    }

    private func makeMissingCourseCard() -> UIView {
        let card  = makeCardContainer()
        let label = UILabel()
        label.translatesAutoresizingMaskIntoConstraints = false
        label.text          = "Course not found."
        label.font          = UIFont.preferredFont(forTextStyle: .callout)
        label.textColor     = .secondaryLabel
        label.textAlignment = .center
        embedInCard(label, in: card)
        return card
    }

    private func makeEngagementCard(views: Int, completions: Int, completionRate: Double) -> UIView {
        let card  = makeCardContainer()
        let stack = UIStackView()
        stack.translatesAutoresizingMaskIntoConstraints = false
        stack.axis    = .vertical
        stack.spacing = 10

        stack.addArrangedSubview(makeSectionLabel("Engagement"))
        stack.addArrangedSubview(makeDivider())

        stack.addArrangedSubview(makeKeyValueRow(key: "Total Views",       value: "\(views)"))
        stack.addArrangedSubview(makeKeyValueRow(key: "Total Completions", value: "\(completions)"))

        let rateText = String(format: "%.1f%%", completionRate * 100)
        stack.addArrangedSubview(makeKeyValueRow(key: "Completion Rate",   value: rateText))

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

    private func embedInCard(_ view: UIView, in card: UIView) {
        card.addSubview(view)
        NSLayoutConstraint.activate([
            view.topAnchor.constraint(equalTo: card.topAnchor, constant: 16),
            view.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 16),
            view.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -16),
            view.bottomAnchor.constraint(equalTo: card.bottomAnchor, constant: -16)
        ])
    }

    // MARK: - Event Type Display Helper

    private func displayName(for eventType: String) -> String {
        switch eventType {
        case "course_view":     return "View"
        case "course_complete": return "Completion"
        case "course_share":    return "Share"
        case "user_login":      return "Login"
        default:
            let spaced = eventType.replacingOccurrences(of: "_", with: " ")
            return spaced.prefix(1).uppercased() + spaced.dropFirst()
        }
    }
}

// MARK: - UITableViewDataSource

extension CourseMetricsViewController: UITableViewDataSource {

    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        recentEvents.isEmpty ? 1 : recentEvents.count
    }

    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        if recentEvents.isEmpty {
            let cell = UITableViewCell(style: .default, reuseIdentifier: nil)
            cell.textLabel?.text      = "No activity recorded yet."
            cell.textLabel?.textColor = .secondaryLabel
            cell.textLabel?.font      = UIFont.preferredFont(forTextStyle: .callout)
            cell.textLabel?.textAlignment = .center
            cell.selectionStyle       = .none
            return cell
        }

        let cell = tableView.dequeueReusableCell(withIdentifier: EventCell.reuseID, for: indexPath) as! EventCell
        let item = recentEvents[indexPath.row]
        cell.configure(
            eventType: displayName(for: item.eventType),
            userId:    item.userId,
            date:      item.date
        )
        return cell
    }
}

// MARK: - UITableViewDelegate

extension CourseMetricsViewController: UITableViewDelegate {

    func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
    }
}

// MARK: - EventCell

private final class EventCell: UITableViewCell {

    static let reuseID = "EventCell"

    private let eventTypeLabel: UILabel = {
        let lbl = UILabel()
        lbl.translatesAutoresizingMaskIntoConstraints = false
        lbl.font      = UIFont.systemFont(ofSize: 14, weight: .semibold)
        lbl.textColor = .label
        return lbl
    }()

    private let userLabel: UILabel = {
        let lbl = UILabel()
        lbl.translatesAutoresizingMaskIntoConstraints = false
        lbl.font      = UIFont.preferredFont(forTextStyle: .caption1)
        lbl.textColor = .secondaryLabel
        return lbl
    }()

    private let dateLabel: UILabel = {
        let lbl = UILabel()
        lbl.translatesAutoresizingMaskIntoConstraints = false
        lbl.font          = UIFont.preferredFont(forTextStyle: .caption2)
        lbl.textColor     = .tertiaryLabel
        lbl.textAlignment = .right
        lbl.setContentHuggingPriority(.required, for: .horizontal)
        return lbl
    }()

    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: style, reuseIdentifier: reuseIdentifier)
        selectionStyle = .none

        let textStack = UIStackView(arrangedSubviews: [eventTypeLabel, userLabel])
        textStack.translatesAutoresizingMaskIntoConstraints = false
        textStack.axis    = .vertical
        textStack.spacing = 2

        let row = UIStackView(arrangedSubviews: [textStack, dateLabel])
        row.translatesAutoresizingMaskIntoConstraints = false
        row.axis      = .horizontal
        row.alignment = .center
        row.spacing   = 8

        contentView.addSubview(row)
        NSLayoutConstraint.activate([
            row.topAnchor.constraint(equalTo: contentView.topAnchor, constant: 10),
            row.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 16),
            row.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -16),
            row.bottomAnchor.constraint(equalTo: contentView.bottomAnchor, constant: -10)
        ])
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func configure(eventType: String, userId: String, date: Date) {
        eventTypeLabel.text = eventType

        let uid = userId.count > 16 ? "\(userId.prefix(16))…" : userId
        userLabel.text = uid.isEmpty ? "—" : "User: \(uid)"

        let fmt = DateFormatter()
        fmt.dateStyle = .short
        fmt.timeStyle = .short
        dateLabel.text = fmt.string(from: date)
    }
}
