import UIKit
import RxSwift
import RxCocoa

// MARK: - TagFilter

struct TagFilter: Equatable {
    var site: String?
    var department: String?
    var confidentiality: String?

    var isEmpty: Bool {
        site == nil && department == nil && confidentiality == nil
    }
}

// MARK: - ChipButton

private final class ChipButton: UIButton {

    var isChipSelected: Bool = false {
        didSet { updateAppearance() }
    }

    private let selectedColor: UIColor
    private let chipTitle: String

    init(title: String, color: UIColor = .systemBlue) {
        self.chipTitle = title
        self.selectedColor = color
        super.init(frame: .zero)
        setupAppearance()
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    private func setupAppearance() {
        setTitle(chipTitle, for: .normal)
        titleLabel?.font = .systemFont(ofSize: 13, weight: .medium)
        layer.cornerRadius = 16
        clipsToBounds = true
        contentEdgeInsets = UIEdgeInsets(top: 6, left: 14, bottom: 6, right: 14)
        heightAnchor.constraint(greaterThanOrEqualToConstant: 32).isActive = true
        updateAppearance()
    }

    private func updateAppearance() {
        if isChipSelected {
            backgroundColor = selectedColor
            setTitleColor(.white, for: .normal)
            layer.borderWidth = 0
        } else {
            backgroundColor = UIColor.systemGray6
            setTitleColor(.secondaryLabel, for: .normal)
            layer.borderWidth = 1
            layer.borderColor = UIColor.separator.cgColor
        }
    }
}

// MARK: - TagFilterBar

final class TagFilterBar: UIView {

    // MARK: Public properties

    let selectedTags: BehaviorRelay<TagFilter>

    // MARK: Private state

    private var sites: [String] = []
    private var departments: [String] = []
    private var confidentialities: [String] = []

    private var siteChips: [ChipButton] = []
    private var deptChips: [ChipButton] = []
    private var confChips: [ChipButton] = []

    // MARK: Subviews

    private let scrollView: UIScrollView = {
        let sv = UIScrollView()
        sv.showsHorizontalScrollIndicator = false
        sv.showsVerticalScrollIndicator = false
        sv.clipsToBounds = false
        sv.translatesAutoresizingMaskIntoConstraints = false
        return sv
    }()

    private let outerStack: UIStackView = {
        let sv = UIStackView()
        sv.axis = .vertical
        sv.spacing = 8
        sv.alignment = .leading
        sv.translatesAutoresizingMaskIntoConstraints = false
        return sv
    }()

    private func makeSectionRow(label: String, chips: UIStackView) -> UIStackView {
        let labelView = UILabel()
        labelView.text = label.uppercased()
        labelView.font = .systemFont(ofSize: 10, weight: .semibold)
        labelView.textColor = .tertiaryLabel
        labelView.setContentHuggingPriority(.required, for: .horizontal)
        labelView.setContentCompressionResistancePriority(.required, for: .horizontal)

        let row = UIStackView(arrangedSubviews: [labelView, chips])
        row.axis = .horizontal
        row.alignment = .center
        row.spacing = 8
        row.translatesAutoresizingMaskIntoConstraints = false
        return row
    }

    private let siteChipStack: UIStackView = {
        let sv = UIStackView()
        sv.axis = .horizontal
        sv.spacing = 6
        sv.alignment = .center
        return sv
    }()

    private let deptChipStack: UIStackView = {
        let sv = UIStackView()
        sv.axis = .horizontal
        sv.spacing = 6
        sv.alignment = .center
        return sv
    }()

    private let confChipStack: UIStackView = {
        let sv = UIStackView()
        sv.axis = .horizontal
        sv.spacing = 6
        sv.alignment = .center
        return sv
    }()

    private lazy var clearButton: UIButton = {
        var config = UIButton.Configuration.plain()
        config.title = "Clear"
        config.baseForegroundColor = .systemBlue
        config.contentInsets = NSDirectionalEdgeInsets(top: 4, leading: 8, bottom: 4, trailing: 8)
        let b = UIButton(configuration: config)
        b.titleLabel?.font = .systemFont(ofSize: 12, weight: .medium)
        b.translatesAutoresizingMaskIntoConstraints = false
        b.addTarget(self, action: #selector(clearAll), for: .touchUpInside)
        b.setContentHuggingPriority(.required, for: .horizontal)
        b.heightAnchor.constraint(greaterThanOrEqualToConstant: 32).isActive = true
        b.isHidden = true
        return b
    }()

    // MARK: Init

    init(initialTags: TagFilter = TagFilter()) {
        self.selectedTags = BehaviorRelay(value: initialTags)
        super.init(frame: .zero)
        commonInit()
    }

    override init(frame: CGRect) {
        self.selectedTags = BehaviorRelay(value: TagFilter())
        super.init(frame: frame)
        commonInit()
    }

    required init?(coder: NSCoder) {
        self.selectedTags = BehaviorRelay(value: TagFilter())
        super.init(coder: coder)
        commonInit()
    }

    private func commonInit() {
        translatesAutoresizingMaskIntoConstraints = false
        backgroundColor = .systemBackground

        addSubview(scrollView)
        scrollView.addSubview(outerStack)

        NSLayoutConstraint.activate([
            scrollView.topAnchor.constraint(equalTo: topAnchor, constant: 8),
            scrollView.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 16),
            scrollView.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -16),
            scrollView.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -8),

            outerStack.topAnchor.constraint(equalTo: scrollView.topAnchor),
            outerStack.leadingAnchor.constraint(equalTo: scrollView.leadingAnchor),
            outerStack.trailingAnchor.constraint(equalTo: scrollView.trailingAnchor),
            outerStack.bottomAnchor.constraint(equalTo: scrollView.bottomAnchor)
        ])

        // Observe tag changes to sync clear button visibility
        selectedTags.subscribe(onNext: { [weak self] tags in
            self?.clearButton.isHidden = tags.isEmpty
        }).dispose()
    }

    // MARK: Public API

    func configure(sites: [String], departments: [String], confidentialities: [String]) {
        self.sites = sites
        self.departments = departments
        self.confidentialities = confidentialities

        rebuildChips()
    }

    // MARK: Chip Building

    private func rebuildChips() {
        // Clear existing
        [siteChipStack, deptChipStack, confChipStack].forEach {
            $0.arrangedSubviews.forEach { $0.removeFromSuperview() }
        }
        outerStack.arrangedSubviews.forEach { $0.removeFromSuperview() }
        siteChips.removeAll()
        deptChips.removeAll()
        confChips.removeAll()

        // Site chips
        if !sites.isEmpty {
            for site in sites {
                let chip = ChipButton(title: site, color: .systemBlue)
                chip.isChipSelected = selectedTags.value.site == site
                chip.addTarget(self, action: #selector(siteChipTapped(_:)), for: .touchUpInside)
                siteChips.append(chip)
                siteChipStack.addArrangedSubview(chip)
            }
            outerStack.addArrangedSubview(makeSectionRow(label: "Site", chips: siteChipStack))
        }

        // Department chips
        if !departments.isEmpty {
            for dept in departments {
                let chip = ChipButton(title: dept, color: .systemPurple)
                chip.isChipSelected = selectedTags.value.department == dept
                chip.addTarget(self, action: #selector(deptChipTapped(_:)), for: .touchUpInside)
                deptChips.append(chip)
                deptChipStack.addArrangedSubview(chip)
            }
            outerStack.addArrangedSubview(makeSectionRow(label: "Dept", chips: deptChipStack))
        }

        // Confidentiality chips
        if !confidentialities.isEmpty {
            for conf in confidentialities {
                let chip = ChipButton(title: conf, color: .systemOrange)
                chip.isChipSelected = selectedTags.value.confidentiality == conf
                chip.addTarget(self, action: #selector(confChipTapped(_:)), for: .touchUpInside)
                confChips.append(chip)
                confChipStack.addArrangedSubview(chip)
            }
            outerStack.addArrangedSubview(makeSectionRow(label: "Conf", chips: confChipStack))
        }

        // Clear button
        if !sites.isEmpty || !departments.isEmpty || !confidentialities.isEmpty {
            let clearRow = UIStackView(arrangedSubviews: [UIView(), clearButton])
            clearRow.axis = .horizontal
            outerStack.addArrangedSubview(clearRow)
        }
    }

    // MARK: Actions

    @objc private func siteChipTapped(_ sender: ChipButton) {
        let siteIndex = siteChips.firstIndex(of: sender)
        let newSite: String?
        if sender.isChipSelected {
            // Deselect
            sender.isChipSelected = false
            newSite = nil
        } else {
            siteChips.forEach { $0.isChipSelected = false }
            sender.isChipSelected = true
            newSite = siteIndex.map { sites[$0] }
        }
        var tags = selectedTags.value
        tags.site = newSite
        selectedTags.accept(tags)
        clearButton.isHidden = tags.isEmpty
    }

    @objc private func deptChipTapped(_ sender: ChipButton) {
        let deptIndex = deptChips.firstIndex(of: sender)
        let newDept: String?
        if sender.isChipSelected {
            sender.isChipSelected = false
            newDept = nil
        } else {
            deptChips.forEach { $0.isChipSelected = false }
            sender.isChipSelected = true
            newDept = deptIndex.map { departments[$0] }
        }
        var tags = selectedTags.value
        tags.department = newDept
        selectedTags.accept(tags)
        clearButton.isHidden = tags.isEmpty
    }

    @objc private func confChipTapped(_ sender: ChipButton) {
        let confIndex = confChips.firstIndex(of: sender)
        let newConf: String?
        if sender.isChipSelected {
            sender.isChipSelected = false
            newConf = nil
        } else {
            confChips.forEach { $0.isChipSelected = false }
            sender.isChipSelected = true
            newConf = confIndex.map { confidentialities[$0] }
        }
        var tags = selectedTags.value
        tags.confidentiality = newConf
        selectedTags.accept(tags)
        clearButton.isHidden = tags.isEmpty
    }

    @objc private func clearAll() {
        siteChips.forEach { $0.isChipSelected = false }
        deptChips.forEach { $0.isChipSelected = false }
        confChips.forEach { $0.isChipSelected = false }
        selectedTags.accept(TagFilter())
        clearButton.isHidden = true
    }

    // MARK: Sync selected state from external changes

    func syncSelection(to tagSet: TagFilter) {
        for (i, chip) in siteChips.enumerated() {
            chip.isChipSelected = sites[i] == tagSet.site
        }
        for (i, chip) in deptChips.enumerated() {
            chip.isChipSelected = departments[i] == tagSet.department
        }
        for (i, chip) in confChips.enumerated() {
            chip.isChipSelected = confidentialities[i] == tagSet.confidentiality
        }
        clearButton.isHidden = tagSet.isEmpty
    }
}
