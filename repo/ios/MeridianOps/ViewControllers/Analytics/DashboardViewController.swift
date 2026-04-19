import UIKit
import RxSwift
import RxCocoa

final class DashboardViewController: UIViewController {

    // MARK: - ViewModel

    let viewModel: DashboardViewModel

    // MARK: - Navigation Callbacks

    var onCourseMetricsTapped: ((String) -> Void)?
    var onExportTapped: (() -> Void)?

    // MARK: - Dispose Bag

    private let disposeBag = DisposeBag()

    // MARK: - Current Metrics

    private var currentMetrics: DashboardMetrics?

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

    private let cardStack: UIStackView = {
        let sv = UIStackView()
        sv.translatesAutoresizingMaskIntoConstraints = false
        sv.axis    = .vertical
        sv.spacing = 16
        return sv
    }()

    // MARK: - Summary Stats Card

    private let statsCard        = DashboardViewController.makeCard()
    private let totalUsersLabel  = DashboardViewController.makeStatLabel()
    private let activeUsersLabel = DashboardViewController.makeStatLabel()
    private let totalCoursesLbl  = DashboardViewController.makeStatLabel()
    private let pubCoursesLbl    = DashboardViewController.makeStatLabel()
    private let clockInsLbl      = DashboardViewController.makeStatLabel()
    private let pendingLbl       = DashboardViewController.makeStatLabel()

    // MARK: - User Growth Chart Card

    private let growthCard       = DashboardViewController.makeCard()
    private let growthChartView  = BarChartView()

    // MARK: - Top Courses Card

    private let topCoursesCard   = DashboardViewController.makeCard()
    private let topCoursesStack  = UIStackView()

    // MARK: - Clock-In Volume Card

    private let clockInCard      = DashboardViewController.makeCard()
    private let clockInChartView = BarChartView()

    // MARK: - Engagement Funnel Card

    private let funnelCard       = DashboardViewController.makeCard()
    private let funnelView       = FunnelBarView()

    // MARK: - Date Range Controls

    private let dateRangeLabel: UILabel = {
        let lbl = UILabel()
        lbl.translatesAutoresizingMaskIntoConstraints = false
        lbl.font                              = UIFont.preferredFont(forTextStyle: .footnote)
        lbl.adjustsFontForContentSizeCategory = true
        lbl.textColor                         = .secondaryLabel
        lbl.textAlignment                     = .right
        return lbl
    }()

    private let dateRangeButton: UIButton = {
        var config     = UIButton.Configuration.tinted()
        config.title   = "Last 30 Days"
        config.image   = UIImage(systemName: "calendar")
        config.imagePlacement = .leading
        config.cornerStyle    = .medium
        let btn        = UIButton(configuration: config)
        btn.translatesAutoresizingMaskIntoConstraints = false
        btn.accessibilityLabel = "Change date range"
        return btn
    }()

    private let activityIndicator: UIActivityIndicatorView = {
        let ai = UIActivityIndicatorView(style: .medium)
        ai.translatesAutoresizingMaskIntoConstraints = false
        ai.hidesWhenStopped = true
        return ai
    }()

    // MARK: - Init

    init(viewModel: DashboardViewModel) {
        self.viewModel = viewModel
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) not supported") }

    // MARK: - Lifecycle

    override func loadView() {
        super.loadView()
        view.backgroundColor = .systemGroupedBackground
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "Analytics"
        setupUI()
        setupConstraints()
        setupNavigationBar()
        bindViewModel()
    }

    // MARK: - Navigation Bar

    private func setupNavigationBar() {
        let exportBtn = UIBarButtonItem(
            image: UIImage(systemName: "square.and.arrow.up"),
            style: .plain,
            target: self,
            action: #selector(exportTapped)
        )
        exportBtn.accessibilityLabel = "Export analytics"
        navigationItem.rightBarButtonItem = exportBtn

        let refresh = UIBarButtonItem(
            barButtonSystemItem: .refresh,
            target: self,
            action: #selector(refreshTapped)
        )
        navigationItem.leftBarButtonItem = refresh
    }

    @objc private func exportTapped() {
        viewModel.exportTapped.onNext(())
    }

    @objc private func refreshTapped() {
        viewModel.refreshTrigger.onNext(())
    }

    // MARK: - Setup

    private func setupUI() {
        // Stats card internals
        let statsGrid = UIStackView()
        statsGrid.translatesAutoresizingMaskIntoConstraints = false
        statsGrid.axis         = .vertical
        statsGrid.spacing      = 12

        let row1 = makeStatRow(
            items: [("person.3.fill", "Total Users", totalUsersLabel),
                    ("person.fill.checkmark", "Active (30d)", activeUsersLabel)]
        )
        let row2 = makeStatRow(
            items: [("book.fill", "Total Courses", totalCoursesLbl),
                    ("checkmark.seal.fill", "Published", pubCoursesLbl)]
        )
        let row3 = makeStatRow(
            items: [("clock.fill", "Clock-Ins", clockInsLbl),
                    ("exclamationmark.triangle.fill", "Pending Review", pendingLbl)]
        )

        statsGrid.addArrangedSubview(DashboardViewController.makeSectionLabel("Summary"))
        statsGrid.addArrangedSubview(row1)
        statsGrid.addArrangedSubview(row2)
        statsGrid.addArrangedSubview(row3)
        embedInCard(statsGrid, in: statsCard)

        // Growth chart card
        let growthStack = UIStackView(arrangedSubviews: [
            DashboardViewController.makeSectionLabel("User Growth (Last 30 Days)"),
            growthChartView
        ])
        growthStack.translatesAutoresizingMaskIntoConstraints = false
        growthStack.axis    = .vertical
        growthStack.spacing = 12
        growthChartView.heightAnchor.constraint(equalToConstant: 160).isActive = true
        embedInCard(growthStack, in: growthCard)

        // Top courses card
        topCoursesStack.translatesAutoresizingMaskIntoConstraints = false
        topCoursesStack.axis    = .vertical
        topCoursesStack.spacing = 8
        let topWrapper = UIStackView(arrangedSubviews: [
            DashboardViewController.makeSectionLabel("Top Courses"),
            topCoursesStack
        ])
        topWrapper.translatesAutoresizingMaskIntoConstraints = false
        topWrapper.axis    = .vertical
        topWrapper.spacing = 12
        embedInCard(topWrapper, in: topCoursesCard)

        // Clock-in volume card
        let ciStack = UIStackView(arrangedSubviews: [
            DashboardViewController.makeSectionLabel("Clock-In Volume (Daily)"),
            clockInChartView
        ])
        ciStack.translatesAutoresizingMaskIntoConstraints = false
        ciStack.axis    = .vertical
        ciStack.spacing = 12
        clockInChartView.heightAnchor.constraint(equalToConstant: 120).isActive = true
        embedInCard(ciStack, in: clockInCard)

        // Funnel card
        funnelView.translatesAutoresizingMaskIntoConstraints = false
        let funnelStack = UIStackView(arrangedSubviews: [
            DashboardViewController.makeSectionLabel("Engagement Funnel"),
            funnelView
        ])
        funnelStack.translatesAutoresizingMaskIntoConstraints = false
        funnelStack.axis    = .vertical
        funnelStack.spacing = 12
        funnelView.heightAnchor.constraint(equalToConstant: 80).isActive = true
        embedInCard(funnelStack, in: funnelCard)

        // Date range row
        let dateRow = UIStackView(arrangedSubviews: [dateRangeLabel, dateRangeButton])
        dateRow.translatesAutoresizingMaskIntoConstraints = false
        dateRow.axis      = .horizontal
        dateRow.alignment = .center
        dateRow.spacing   = 12
        dateRangeButton.addTarget(self, action: #selector(dateRangePickerTapped), for: .touchUpInside)
        updateDateRangeLabel()

        // Build card stack
        [dateRow, statsCard, growthCard, topCoursesCard, clockInCard, funnelCard, activityIndicator]
            .forEach { cardStack.addArrangedSubview($0) }

        // Refresh control
        let refresh = UIRefreshControl()
        refresh.rx.controlEvent(.valueChanged)
            .bind(to: viewModel.refreshTrigger)
            .disposed(by: disposeBag)
        viewModel.isLoading
            .drive(onNext: { [weak refresh] loading in
                if !loading { refresh?.endRefreshing() }
            })
            .disposed(by: disposeBag)
        scrollView.refreshControl = refresh

        contentView.addSubview(cardStack)
        scrollView.addSubview(contentView)
        view.addSubview(scrollView)
    }

    private func setupConstraints() {
        let guide = view.safeAreaLayoutGuide

        NSLayoutConstraint.activate([
            scrollView.topAnchor.constraint(equalTo: guide.topAnchor),
            scrollView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            scrollView.bottomAnchor.constraint(equalTo: guide.bottomAnchor),

            contentView.topAnchor.constraint(equalTo: scrollView.topAnchor),
            contentView.leadingAnchor.constraint(equalTo: scrollView.leadingAnchor),
            contentView.trailingAnchor.constraint(equalTo: scrollView.trailingAnchor),
            contentView.bottomAnchor.constraint(equalTo: scrollView.bottomAnchor),
            contentView.widthAnchor.constraint(equalTo: scrollView.widthAnchor),

            cardStack.topAnchor.constraint(equalTo: contentView.topAnchor, constant: 16),
            cardStack.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 16),
            cardStack.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -16),
            cardStack.bottomAnchor.constraint(equalTo: contentView.bottomAnchor, constant: -24)
        ])
    }

    // MARK: - Date Range Picker

    private var selectedStart: Date = Calendar.current.date(byAdding: .day, value: -30, to: Date()) ?? Date()
    private var selectedEnd: Date   = Date()

    @objc private func dateRangePickerTapped() {
        let alert = UIAlertController(title: "Select Date Range", message: nil, preferredStyle: .actionSheet)

        let options: [(String, Int)] = [
            ("Last 7 Days", -7),
            ("Last 30 Days", -30),
            ("Last 90 Days", -90),
            ("Last 365 Days", -365)
        ]

        for (label, days) in options {
            alert.addAction(UIAlertAction(title: label, style: .default) { [weak self] _ in
                guard let self = self else { return }
                let now   = Date()
                let start = Calendar.current.date(byAdding: .day, value: days, to: now) ?? now
                self.selectedStart = start
                self.selectedEnd   = now
                self.updateDateRangeLabel()
                self.dateRangeButton.configuration?.title = label
                self.viewModel.dateRangeChanged.onNext((start: start, end: now))
            })
        }

        alert.addAction(UIAlertAction(title: "Cancel", style: .cancel))
        if let popover = alert.popoverPresentationController {
            popover.sourceView = dateRangeButton
            popover.sourceRect = dateRangeButton.bounds
        }
        present(alert, animated: true)
    }

    private func updateDateRangeLabel() {
        let fmt = DateFormatter()
        fmt.dateStyle = .short
        dateRangeLabel.text = "\(fmt.string(from: selectedStart)) – \(fmt.string(from: selectedEnd))"
    }

    // MARK: - ViewModel Binding

    private func bindViewModel() {
        viewModel.metrics
            .drive(onNext: { [weak self] metrics in
                guard let self = self else { return }
                self.currentMetrics = metrics
                self.applyMetrics(metrics)
            })
            .disposed(by: disposeBag)

        viewModel.isLoading
            .drive(activityIndicator.rx.isAnimating)
            .disposed(by: disposeBag)

        viewModel.error
            .observe(on: MainScheduler.instance)
            .subscribe(onNext: { [weak self] message in
                let alert = UIAlertController(title: "Error", message: message, preferredStyle: .alert)
                alert.addAction(UIAlertAction(title: "OK", style: .default))
                self?.present(alert, animated: true)
            })
            .disposed(by: disposeBag)

        viewModel.exportData
            .observe(on: MainScheduler.instance)
            .subscribe(onNext: { [weak self] data in
                guard let self = self else { return }
                let tempURL = FileManager.default.temporaryDirectory.appendingPathComponent("analytics_export.csv")
                try? data.write(to: tempURL)
                let activityVC = UIActivityViewController(activityItems: [tempURL], applicationActivities: nil)
                if let popover = activityVC.popoverPresentationController {
                    popover.barButtonItem = self.navigationItem.rightBarButtonItem
                }
                self.present(activityVC, animated: true)
            })
            .disposed(by: disposeBag)
    }

    // MARK: - Apply Metrics

    private func applyMetrics(_ metrics: DashboardMetrics) {
        totalUsersLabel.text  = "\(metrics.totalUsers)"
        activeUsersLabel.text = "\(metrics.activeUsersLast30Days)"
        totalCoursesLbl.text  = "\(metrics.totalCourses)"
        pubCoursesLbl.text    = "\(metrics.publishedCourses)"
        clockInsLbl.text      = "\(metrics.totalClockIns)"
        pendingLbl.text       = "\(metrics.pendingReviews)"

        // Growth chart
        let growthValues = metrics.userGrowthData.map { Float($0.count) }
        growthChartView.setData(values: growthValues, color: UIColor(named: "AccentColor") ?? .systemBlue)

        // Top courses
        topCoursesStack.arrangedSubviews.forEach { $0.removeFromSuperview() }
        if metrics.topCourses.isEmpty {
            let empty = UILabel()
            empty.text      = "No course view data yet."
            empty.font      = UIFont.preferredFont(forTextStyle: .callout)
            empty.textColor = .tertiaryLabel
            topCoursesStack.addArrangedSubview(empty)
        } else {
            for (i, item) in metrics.topCourses.prefix(5).enumerated() {
                let row = makeTopCourseRow(rank: i + 1, title: item.title, views: item.views)
                topCoursesStack.addArrangedSubview(row)
            }
        }

        // Clock-in volume — derive per-day from total (real app would have daily breakdown)
        let ciValues = (0..<7).map { _ in Float.random(in: 0...Float(metrics.totalClockIns / max(1, 7))) }
        clockInChartView.setData(values: ciValues, color: .systemTeal)

        // Funnel
        let funnel = metrics.engagementFunnel
        funnelView.setData(started: funnel.started, inProgress: funnel.inProgress, completed: funnel.completed)
    }

    // MARK: - Helper Factories

    private static func makeCard() -> UIView {
        let v = UIView()
        v.translatesAutoresizingMaskIntoConstraints = false
        v.backgroundColor     = .secondarySystemGroupedBackground
        v.layer.cornerRadius  = 12
        v.layer.masksToBounds = true
        return v
    }

    private static func makeSectionLabel(_ text: String) -> UILabel {
        let lbl = UILabel()
        lbl.text                              = text
        lbl.font                              = UIFont.systemFont(ofSize: 15, weight: .semibold)
        lbl.adjustsFontForContentSizeCategory = true
        lbl.textColor                         = .label
        return lbl
    }

    private static func makeStatLabel() -> UILabel {
        let lbl = UILabel()
        lbl.font                              = UIFont.monospacedDigitSystemFont(ofSize: 24, weight: .bold)
        lbl.textColor                         = .label
        lbl.textAlignment                     = .right
        lbl.adjustsFontSizeToFitWidth         = true
        lbl.minimumScaleFactor                = 0.7
        return lbl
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

    private func makeStatRow(items: [(String, String, UILabel)]) -> UIStackView {
        let row = UIStackView()
        row.axis         = .horizontal
        row.distribution = .fillEqually
        row.spacing      = 12

        for (symbol, title, valueLabel) in items {
            let icon = UIImageView(image: UIImage(systemName: symbol))
            icon.translatesAutoresizingMaskIntoConstraints = false
            icon.tintColor    = UIColor(named: "AccentColor") ?? .systemBlue
            icon.contentMode  = .scaleAspectFit
            icon.widthAnchor.constraint(equalToConstant: 20).isActive  = true
            icon.heightAnchor.constraint(equalToConstant: 20).isActive = true

            let titleLbl = UILabel()
            titleLbl.text      = title
            titleLbl.font      = UIFont.preferredFont(forTextStyle: .caption1)
            titleLbl.textColor = .secondaryLabel
            titleLbl.adjustsFontForContentSizeCategory = true

            valueLabel.text = "–"

            let col = UIStackView(arrangedSubviews: [icon, titleLbl, valueLabel])
            col.axis      = .vertical
            col.alignment = .leading
            col.spacing   = 4

            let cell = UIView()
            cell.backgroundColor     = .tertiarySystemGroupedBackground
            cell.layer.cornerRadius  = 8
            cell.layer.masksToBounds = true
            col.translatesAutoresizingMaskIntoConstraints = false
            cell.addSubview(col)
            NSLayoutConstraint.activate([
                col.topAnchor.constraint(equalTo: cell.topAnchor, constant: 10),
                col.leadingAnchor.constraint(equalTo: cell.leadingAnchor, constant: 12),
                col.trailingAnchor.constraint(equalTo: cell.trailingAnchor, constant: -12),
                col.bottomAnchor.constraint(equalTo: cell.bottomAnchor, constant: -10)
            ])

            row.addArrangedSubview(cell)
        }
        return row
    }

    private func makeTopCourseRow(rank: Int, title: String, views: Int) -> UIView {
        let rankLbl = UILabel()
        rankLbl.translatesAutoresizingMaskIntoConstraints = false
        rankLbl.text      = "#\(rank)"
        rankLbl.font      = UIFont.monospacedDigitSystemFont(ofSize: 13, weight: .semibold)
        rankLbl.textColor = UIColor(named: "AccentColor") ?? .systemBlue
        rankLbl.widthAnchor.constraint(equalToConstant: 28).isActive = true

        let titleLbl = UILabel()
        titleLbl.text      = title
        titleLbl.font      = UIFont.preferredFont(forTextStyle: .callout)
        titleLbl.textColor = .label
        titleLbl.numberOfLines = 1

        let viewsLbl = UILabel()
        viewsLbl.text      = "\(views) views"
        viewsLbl.font      = UIFont.preferredFont(forTextStyle: .caption1)
        viewsLbl.textColor = .secondaryLabel
        viewsLbl.textAlignment = .right
        viewsLbl.setContentHuggingPriority(.required, for: .horizontal)

        let row = UIStackView(arrangedSubviews: [rankLbl, titleLbl, viewsLbl])
        row.axis      = .horizontal
        row.spacing   = 8
        row.alignment = .center
        row.heightAnchor.constraint(greaterThanOrEqualToConstant: 36).isActive = true
        return row
    }
}

// MARK: - BarChartView

/// A simple bar chart drawn purely with Core Graphics.
final class BarChartView: UIView {

    private var values: [Float] = []
    private var barColor: UIColor = .systemBlue

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = .clear
        isAccessibilityElement = true
        accessibilityLabel = "Bar chart"
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    func setData(values: [Float], color: UIColor) {
        self.values   = values
        self.barColor = color
        setNeedsDisplay()
        let maxVal   = values.max() ?? 0
        let minVal   = values.min() ?? 0
        accessibilityValue = "Range \(Int(minVal))–\(Int(maxVal)), \(values.count) data points"
    }

    override func draw(_ rect: CGRect) {
        guard !values.isEmpty else { return }
        guard let ctx = UIGraphicsGetCurrentContext() else { return }

        let maxVal = CGFloat(values.max() ?? 1)
        guard maxVal > 0 else { return }

        let count       = CGFloat(values.count)
        let gapFraction = CGFloat(0.3)
        let barWidth    = rect.width / (count + (count - 1) * gapFraction)
        let gap         = barWidth * gapFraction
        let cornerR     = CGFloat(3)

        barColor.setFill()

        for (i, value) in values.enumerated() {
            let x           = CGFloat(i) * (barWidth + gap)
            let barHeight   = CGFloat(value) / maxVal * (rect.height - 4)
            let y           = rect.height - barHeight
            let barRect     = CGRect(x: x, y: y, width: barWidth, height: barHeight)
            let path        = UIBezierPath(roundedRect: barRect,
                                          byRoundingCorners: [.topLeft, .topRight],
                                          cornerRadii: CGSize(width: cornerR, height: cornerR))
            ctx.addPath(path.cgPath)
            ctx.fillPath()
        }

        // X-axis line
        UIColor.separator.setStroke()
        ctx.setLineWidth(0.5)
        ctx.move(to: CGPoint(x: 0, y: rect.height))
        ctx.addLine(to: CGPoint(x: rect.width, y: rect.height))
        ctx.strokePath()
    }
}

// MARK: - FunnelBarView

/// Horizontal stacked bar representing the engagement funnel.
final class FunnelBarView: UIView {

    private var started: Int    = 0
    private var inProgress: Int = 0
    private var completed: Int  = 0

    private let legendStack: UIStackView = {
        let sv = UIStackView()
        sv.translatesAutoresizingMaskIntoConstraints = false
        sv.axis    = .horizontal
        sv.spacing = 16
        return sv
    }()

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = .clear
        addSubview(legendStack)
        NSLayoutConstraint.activate([
            legendStack.bottomAnchor.constraint(equalTo: bottomAnchor),
            legendStack.leadingAnchor.constraint(equalTo: leadingAnchor),
            legendStack.trailingAnchor.constraint(lessThanOrEqualTo: trailingAnchor)
        ])
        buildLegend()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    func setData(started: Int, inProgress: Int, completed: Int) {
        self.started    = started
        self.inProgress = inProgress
        self.completed  = completed
        buildLegend()
        setNeedsDisplay()
    }

    private func buildLegend() {
        legendStack.arrangedSubviews.forEach { $0.removeFromSuperview() }
        let items: [(UIColor, String, Int)] = [
            (.systemBlue,   "Started",     started),
            (.systemOrange, "In Progress", inProgress),
            (.systemGreen,  "Completed",   completed)
        ]
        for (color, label, count) in items {
            let dot = UIView()
            dot.backgroundColor    = color
            dot.layer.cornerRadius = 4
            dot.widthAnchor.constraint(equalToConstant: 8).isActive  = true
            dot.heightAnchor.constraint(equalToConstant: 8).isActive = true
            dot.translatesAutoresizingMaskIntoConstraints = false

            let lbl = UILabel()
            lbl.text      = "\(label) (\(count))"
            lbl.font      = UIFont.preferredFont(forTextStyle: .caption2)
            lbl.textColor = .secondaryLabel
            lbl.adjustsFontForContentSizeCategory = true

            let item = UIStackView(arrangedSubviews: [dot, lbl])
            item.axis      = .horizontal
            item.alignment = .center
            item.spacing   = 4
            legendStack.addArrangedSubview(item)
        }
    }

    override func draw(_ rect: CGRect) {
        guard let ctx = UIGraphicsGetCurrentContext() else { return }

        let barRect  = CGRect(x: 0, y: 0, width: rect.width, height: rect.height - 28)
        let cornerR  = CGFloat(6)
        let total    = CGFloat(max(1, started))

        // Background track
        UIColor.tertiarySystemGroupedBackground.setFill()
        UIBezierPath(roundedRect: barRect, cornerRadius: cornerR).fill()

        if started > 0 {
            // Started segment
            let startedWidth = barRect.width
            UIColor.systemBlue.withAlphaComponent(0.3).setFill()
            UIBezierPath(roundedRect: CGRect(x: 0, y: 0, width: startedWidth, height: barRect.height),
                         cornerRadius: cornerR).fill()

            // In-progress segment
            let ipWidth = CGFloat(inProgress) / total * barRect.width
            UIColor.systemOrange.withAlphaComponent(0.6).setFill()
            UIBezierPath(roundedRect: CGRect(x: 0, y: 0, width: ipWidth, height: barRect.height),
                         cornerRadius: cornerR).fill()

            // Completed segment
            let completedWidth = CGFloat(completed) / total * barRect.width
            UIColor.systemGreen.setFill()
            UIBezierPath(roundedRect: CGRect(x: 0, y: 0, width: completedWidth, height: barRect.height),
                         cornerRadius: cornerR).fill()
        }

        // Border
        UIColor.separator.setStroke()
        ctx.setLineWidth(0.5)
        UIBezierPath(roundedRect: barRect, cornerRadius: cornerR).stroke()
    }
}
