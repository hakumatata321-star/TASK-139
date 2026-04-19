import UIKit
import RxSwift
import RxCocoa
import CoreLocation
import MapKit

final class ClockInViewController: UIViewController {

    // MARK: - ViewModel

    private let viewModel: ClockInViewModel

    // MARK: - Coordinator Callbacks

    var onHistoryTapped: (() -> Void)?
    var onReviewQueueTapped: (() -> Void)?

    // MARK: - Dispose Bag

    private let disposeBag = DisposeBag()

    // MARK: - UI Elements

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

    // Map / location thumbnail
    private let mapView: MKMapView = {
        let mv = MKMapView()
        mv.translatesAutoresizingMaskIntoConstraints = false
        mv.isUserInteractionEnabled = false
        mv.layer.cornerRadius       = 12
        mv.layer.masksToBounds      = true
        mv.showsUserLocation        = true
        return mv
    }()

    private let locationDeniedView: UIView = {
        let v = UIView()
        v.translatesAutoresizingMaskIntoConstraints = false
        v.backgroundColor     = .secondarySystemGroupedBackground
        v.layer.cornerRadius  = 12
        v.layer.masksToBounds = true
        v.isHidden            = true

        let icon = UIImageView(image: UIImage(systemName: "location.slash.fill"))
        icon.translatesAutoresizingMaskIntoConstraints = false
        icon.tintColor   = .tertiaryLabel
        icon.contentMode = .scaleAspectFit

        let lbl = UILabel()
        lbl.translatesAutoresizingMaskIntoConstraints = false
        lbl.text                              = "Location access required"
        lbl.font                              = UIFont.preferredFont(forTextStyle: .callout)
        lbl.adjustsFontForContentSizeCategory = true
        lbl.textColor                         = .secondaryLabel
        lbl.textAlignment                     = .center

        let sublbl = UILabel()
        sublbl.translatesAutoresizingMaskIntoConstraints = false
        sublbl.text                              = "Enable location in Settings to clock in."
        sublbl.font                              = UIFont.preferredFont(forTextStyle: .footnote)
        sublbl.adjustsFontForContentSizeCategory = true
        sublbl.textColor                         = .tertiaryLabel
        sublbl.textAlignment                     = .center
        sublbl.numberOfLines                     = 2

        let stack = UIStackView(arrangedSubviews: [icon, lbl, sublbl])
        stack.translatesAutoresizingMaskIntoConstraints = false
        stack.axis      = .vertical
        stack.alignment = .center
        stack.spacing   = 8

        v.addSubview(stack)
        NSLayoutConstraint.activate([
            icon.widthAnchor.constraint(equalToConstant: 48),
            icon.heightAnchor.constraint(equalToConstant: 48),
            stack.centerXAnchor.constraint(equalTo: v.centerXAnchor),
            stack.centerYAnchor.constraint(equalTo: v.centerYAnchor),
            stack.leadingAnchor.constraint(greaterThanOrEqualTo: v.leadingAnchor, constant: 16),
            stack.trailingAnchor.constraint(lessThanOrEqualTo: v.trailingAnchor, constant: -16)
        ])
        return v
    }()

    // Time display
    private let timeLabel: UILabel = {
        let lbl = UILabel()
        lbl.translatesAutoresizingMaskIntoConstraints = false
        lbl.font                              = UIFont.monospacedDigitSystemFont(ofSize: 48, weight: .light)
        lbl.textColor                         = .label
        lbl.textAlignment                     = .center
        lbl.adjustsFontSizeToFitWidth         = true
        lbl.minimumScaleFactor                = 0.6
        lbl.accessibilityLabel                = "Current time"
        return lbl
    }()

    private let dateLabelSmall: UILabel = {
        let lbl = UILabel()
        lbl.translatesAutoresizingMaskIntoConstraints = false
        lbl.font                              = UIFont.preferredFont(forTextStyle: .callout)
        lbl.adjustsFontForContentSizeCategory = true
        lbl.textColor                         = .secondaryLabel
        lbl.textAlignment                     = .center
        return lbl
    }()

    // Check-In button
    private let checkInButton: UIButton = {
        var config                    = UIButton.Configuration.filled()
        config.title                  = "Check In"
        config.cornerStyle            = .capsule
        config.baseBackgroundColor    = .systemGreen
        config.contentInsets          = NSDirectionalEdgeInsets(top: 20, leading: 48, bottom: 20, trailing: 48)
        config.titleTextAttributesTransformer = UIConfigurationTextAttributesTransformer { attr in
            var mutable = attr
            mutable.font = UIFont.systemFont(ofSize: 22, weight: .semibold)
            return mutable
        }
        let btn                       = UIButton(configuration: config)
        btn.translatesAutoresizingMaskIntoConstraints = false
        btn.layer.shadowColor         = UIColor.systemGreen.cgColor
        btn.layer.shadowOpacity       = 0.40
        btn.layer.shadowRadius        = 12
        btn.layer.shadowOffset        = CGSize(width: 0, height: 6)
        btn.accessibilityLabel        = "Check In"
        return btn
    }()

    // Last clock-in card
    private let lastClockInCard: UIView = {
        let v = UIView()
        v.translatesAutoresizingMaskIntoConstraints = false
        v.backgroundColor     = .secondarySystemGroupedBackground
        v.layer.cornerRadius  = 12
        v.layer.masksToBounds = true
        return v
    }()

    private let lastClockInTitleLabel: UILabel = {
        let lbl = UILabel()
        lbl.text      = "Last Clock-In"
        lbl.font      = UIFont.systemFont(ofSize: 13, weight: .semibold)
        lbl.textColor = .secondaryLabel
        return lbl
    }()

    private let lastClockInTimeLabel: UILabel = {
        let lbl = UILabel()
        lbl.font      = UIFont.preferredFont(forTextStyle: .body)
        lbl.textColor = .label
        lbl.numberOfLines = 2
        return lbl
    }()

    private let lastClockInStatusLabel: UILabel = {
        let lbl = UILabel()
        lbl.font                              = UIFont.systemFont(ofSize: 11, weight: .semibold)
        lbl.textColor                         = .white
        lbl.textAlignment                     = .center
        lbl.layer.cornerRadius                = 4
        lbl.layer.masksToBounds               = true
        return lbl
    }()

    // Risk indicator
    private let riskCard: UIView = {
        let v = UIView()
        v.translatesAutoresizingMaskIntoConstraints = false
        v.backgroundColor     = .secondarySystemGroupedBackground
        v.layer.cornerRadius  = 12
        v.layer.masksToBounds = true
        v.isHidden            = true
        return v
    }()

    private let riskTitleLabel: UILabel = {
        let lbl = UILabel()
        lbl.text      = "Risk Level"
        lbl.font      = UIFont.systemFont(ofSize: 13, weight: .semibold)
        lbl.textColor = .secondaryLabel
        return lbl
    }()

    private let riskValueLabel: UILabel = {
        let lbl = UILabel()
        lbl.font      = UIFont.systemFont(ofSize: 16, weight: .bold)
        lbl.textColor = .label
        return lbl
    }()

    // Pending review status card
    private let reviewStatusCard: UIView = {
        let v = UIView()
        v.translatesAutoresizingMaskIntoConstraints = false
        v.backgroundColor     = UIColor.systemOrange.withAlphaComponent(0.15)
        v.layer.cornerRadius  = 12
        v.layer.masksToBounds = true
        v.isHidden            = true
        return v
    }()

    private let reviewStatusLabel: UILabel = {
        let lbl = UILabel()
        lbl.translatesAutoresizingMaskIntoConstraints = false
        lbl.text                              = "Your last clock-in is pending manager review."
        lbl.font                              = UIFont.preferredFont(forTextStyle: .callout)
        lbl.adjustsFontForContentSizeCategory = true
        lbl.textColor                         = .systemOrange
        lbl.numberOfLines                     = 0
        lbl.textAlignment                     = .center
        return lbl
    }()

    private let activityIndicator: UIActivityIndicatorView = {
        let ai = UIActivityIndicatorView(style: .medium)
        ai.translatesAutoresizingMaskIntoConstraints = false
        ai.hidesWhenStopped = true
        return ai
    }()

    private var clockTimer: Timer?

    // MARK: - Init

    init(viewModel: ClockInViewModel) {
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
        setupUI()
        setupConstraints()
        setupNavigationBar()
        bindViewModel()
        startClock()
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        clockTimer?.invalidate()
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        startClock()
    }

    // MARK: - Navigation Bar

    private func setupNavigationBar() {
        var items: [UIBarButtonItem] = []

        let historyBtn = UIBarButtonItem(
            image: UIImage(systemName: "clock.arrow.circlepath"),
            style: .plain,
            target: self,
            action: #selector(historyTapped)
        )
        historyBtn.accessibilityLabel = "Clock-in history"
        items.append(historyBtn)

        if onReviewQueueTapped != nil {
            let queueBtn = UIBarButtonItem(
                image: UIImage(systemName: "list.bullet.clipboard"),
                style: .plain,
                target: self,
                action: #selector(reviewQueueTapped)
            )
            queueBtn.accessibilityLabel = "Review queue"
            items.append(queueBtn)
        }

        navigationItem.rightBarButtonItems = items
    }

    @objc private func historyTapped() {
        onHistoryTapped?()
    }

    @objc private func reviewQueueTapped() {
        onReviewQueueTapped?()
    }

    // MARK: - Clock Timer

    private func startClock() {
        clockTimer?.invalidate()
        updateClockLabel()
        clockTimer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
            self?.updateClockLabel()
        }
    }

    private func updateClockLabel() {
        let timeFormatter = DateFormatter()
        timeFormatter.dateFormat = "HH:mm:ss"
        timeLabel.text = timeFormatter.string(from: Date())

        let dateFormatter = DateFormatter()
        dateFormatter.dateStyle = .full
        dateLabelSmall.text = dateFormatter.string(from: Date())
    }

    // MARK: - Setup

    private func setupUI() {
        // Last clock-in card internals
        let lastClockInStack = UIStackView(arrangedSubviews: [lastClockInTitleLabel, lastClockInTimeLabel, lastClockInStatusLabel])
        lastClockInStack.translatesAutoresizingMaskIntoConstraints = false
        lastClockInStack.axis    = .vertical
        lastClockInStack.spacing = 6
        lastClockInCard.addSubview(lastClockInStack)
        NSLayoutConstraint.activate([
            lastClockInStack.topAnchor.constraint(equalTo: lastClockInCard.topAnchor, constant: 12),
            lastClockInStack.leadingAnchor.constraint(equalTo: lastClockInCard.leadingAnchor, constant: 16),
            lastClockInStack.trailingAnchor.constraint(equalTo: lastClockInCard.trailingAnchor, constant: -16),
            lastClockInStack.bottomAnchor.constraint(equalTo: lastClockInCard.bottomAnchor, constant: -12)
        ])

        // Risk card internals
        let riskStack = UIStackView(arrangedSubviews: [riskTitleLabel, riskValueLabel])
        riskStack.translatesAutoresizingMaskIntoConstraints = false
        riskStack.axis    = .vertical
        riskStack.spacing = 4
        riskCard.addSubview(riskStack)
        NSLayoutConstraint.activate([
            riskStack.topAnchor.constraint(equalTo: riskCard.topAnchor, constant: 12),
            riskStack.leadingAnchor.constraint(equalTo: riskCard.leadingAnchor, constant: 16),
            riskStack.trailingAnchor.constraint(equalTo: riskCard.trailingAnchor, constant: -16),
            riskStack.bottomAnchor.constraint(equalTo: riskCard.bottomAnchor, constant: -12)
        ])

        // Review card
        reviewStatusCard.addSubview(reviewStatusLabel)
        NSLayoutConstraint.activate([
            reviewStatusLabel.topAnchor.constraint(equalTo: reviewStatusCard.topAnchor, constant: 12),
            reviewStatusLabel.leadingAnchor.constraint(equalTo: reviewStatusCard.leadingAnchor, constant: 16),
            reviewStatusLabel.trailingAnchor.constraint(equalTo: reviewStatusCard.trailingAnchor, constant: -16),
            reviewStatusLabel.bottomAnchor.constraint(equalTo: reviewStatusCard.bottomAnchor, constant: -12)
        ])

        let mainStack = UIStackView(arrangedSubviews: [
            mapView,
            locationDeniedView,
            timeLabel,
            dateLabelSmall,
            checkInButton,
            activityIndicator,
            lastClockInCard,
            riskCard,
            reviewStatusCard
        ])
        mainStack.translatesAutoresizingMaskIntoConstraints = false
        mainStack.axis      = .vertical
        mainStack.alignment = .center
        mainStack.spacing   = 20

        contentView.addSubview(mainStack)
        scrollView.addSubview(contentView)
        view.addSubview(scrollView)

        NSLayoutConstraint.activate([
            mapView.widthAnchor.constraint(equalTo: mainStack.widthAnchor),
            mapView.heightAnchor.constraint(equalToConstant: 200),
            locationDeniedView.widthAnchor.constraint(equalTo: mainStack.widthAnchor),
            locationDeniedView.heightAnchor.constraint(equalToConstant: 140),
            lastClockInCard.widthAnchor.constraint(equalTo: mainStack.widthAnchor),
            riskCard.widthAnchor.constraint(equalTo: mainStack.widthAnchor),
            reviewStatusCard.widthAnchor.constraint(equalTo: mainStack.widthAnchor),
            checkInButton.heightAnchor.constraint(greaterThanOrEqualToConstant: 66)
        ])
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
            contentView.widthAnchor.constraint(equalTo: scrollView.widthAnchor)
        ])

        // mainStack constraints (looked up by its position in contentView)
        if let mainStack = contentView.subviews.first(where: { $0 is UIStackView }) {
            NSLayoutConstraint.activate([
                mainStack.topAnchor.constraint(equalTo: contentView.topAnchor, constant: 20),
                mainStack.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 20),
                mainStack.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -20),
                mainStack.bottomAnchor.constraint(equalTo: contentView.bottomAnchor, constant: -40)
            ])
        }
    }

    // MARK: - ViewModel Binding

    private func bindViewModel() {
        // Check-in tap
        checkInButton.rx.tap
            .bind(to: viewModel.checkInTapped)
            .disposed(by: disposeBag)

        // Location authorization
        viewModel.locationAuthorizationStatus
            .drive(onNext: { [weak self] status in
                guard let self = self else { return }
                let denied = (status == .denied || status == .restricted)
                self.locationDeniedView.isHidden = !denied
                self.mapView.isHidden            = denied
                self.checkInButton.isEnabled     = !denied
                UIView.animate(withDuration: 0.2) {
                    self.checkInButton.alpha = denied ? 0.4 : 1.0
                }
            })
            .disposed(by: disposeBag)

        // Current location — update map
        viewModel.currentLocation
            .drive(onNext: { [weak self] coord in
                guard let self = self, let coord = coord else { return }
                let region = MKCoordinateRegion(
                    center: coord,
                    latitudinalMeters: 500,
                    longitudinalMeters: 500
                )
                self.mapView.setRegion(region, animated: true)
            })
            .disposed(by: disposeBag)

        // Loading
        viewModel.isLoading
            .drive(activityIndicator.rx.isAnimating)
            .disposed(by: disposeBag)

        viewModel.isLoading
            .drive(onNext: { [weak self] loading in
                self?.checkInButton.isEnabled = !loading
                UIView.animate(withDuration: 0.15) {
                    self?.checkInButton.alpha = loading ? 0.6 : 1.0
                }
            })
            .disposed(by: disposeBag)

        // Last clock-in
        viewModel.lastClockIn
            .drive(onNext: { [weak self] clockIn in
                guard let self = self else { return }
                guard let clockIn = clockIn else {
                    self.lastClockInTimeLabel.text  = "No previous clock-in recorded."
                    self.lastClockInStatusLabel.isHidden = true
                    self.riskCard.isHidden          = true
                    self.reviewStatusCard.isHidden  = true
                    return
                }

                let fmt = DateFormatter()
                fmt.dateStyle = .medium
                fmt.timeStyle = .short
                self.lastClockInTimeLabel.text = fmt.string(from: clockIn.submittedAt)

                self.lastClockInStatusLabel.isHidden = false
                switch clockIn.status {
                case .approved:
                    self.lastClockInStatusLabel.text            = " Approved "
                    self.lastClockInStatusLabel.backgroundColor = .systemGreen
                case .pending:
                    self.lastClockInStatusLabel.text            = " Pending Review "
                    self.lastClockInStatusLabel.backgroundColor = .systemOrange
                    self.reviewStatusCard.isHidden              = false
                case .rejected:
                    self.lastClockInStatusLabel.text            = " Rejected "
                    self.lastClockInStatusLabel.backgroundColor = .systemRed
                }

                // Risk
                self.riskCard.isHidden = false
                switch clockIn.riskLevel {
                case .low:
                    self.riskValueLabel.text      = "Low"
                    self.riskValueLabel.textColor = .systemGreen
                case .medium:
                    self.riskValueLabel.text      = "Medium"
                    self.riskValueLabel.textColor = .systemOrange
                case .high:
                    self.riskValueLabel.text      = "High"
                    self.riskValueLabel.textColor = .systemRed
                }
            })
            .disposed(by: disposeBag)

        // Clock-in result (success)
        viewModel.clockInResult
            .observe(on: MainScheduler.instance)
            .subscribe(onNext: { [weak self] clockIn in
                guard let self = self else { return }
                let impact = UIImpactFeedbackGenerator(style: .medium)
                impact.impactOccurred()

                let title = clockIn.riskLevel == .high
                    ? "Clock-In Pending Review"
                    : "Clocked In Successfully"
                let message = clockIn.riskLevel == .high
                    ? "Your clock-in is high-risk and has been sent for manager review."
                    : "You have been clocked in at \(DateFormatter.localizedString(from: clockIn.submittedAt, dateStyle: .none, timeStyle: .short))."

                let alert = UIAlertController(title: title, message: message, preferredStyle: .alert)
                alert.addAction(UIAlertAction(title: "OK", style: .default))
                self.present(alert, animated: true)
            })
            .disposed(by: disposeBag)

        // Clock-in error
        viewModel.clockInError
            .observe(on: MainScheduler.instance)
            .subscribe(onNext: { [weak self] message in
                let alert = UIAlertController(title: "Clock-In Failed", message: message, preferredStyle: .alert)
                alert.addAction(UIAlertAction(title: "OK", style: .default))
                self?.present(alert, animated: true)
            })
            .disposed(by: disposeBag)
    }
}
