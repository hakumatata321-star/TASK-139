import UIKit
import Foundation
import RealmSwift

// MARK: - ResourceEditorViewController

final class ResourceEditorViewController: UIViewController {

    // MARK: - Private State

    private let courseId: String
    private let chapterId: String

    // Type order matches the segmented control segments below
    private static let resourceTypes: [ResourceType] = [.pdf, .mp4, .url, .docx]

    // MARK: - UI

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

    private let formStack: UIStackView = {
        let sv = UIStackView()
        sv.translatesAutoresizingMaskIntoConstraints = false
        sv.axis    = .vertical
        sv.spacing = 20
        return sv
    }()

    // Title
    private let titleSectionLabel: UILabel = {
        let lbl = UILabel()
        lbl.translatesAutoresizingMaskIntoConstraints = false
        lbl.text      = "Resource Title"
        lbl.font      = UIFont.systemFont(ofSize: 14, weight: .semibold)
        lbl.textColor = .secondaryLabel
        return lbl
    }()

    private let titleField: UITextField = {
        let tf = UITextField()
        tf.translatesAutoresizingMaskIntoConstraints = false
        tf.placeholder     = "Enter resource title"
        tf.borderStyle     = .roundedRect
        tf.font            = UIFont.preferredFont(forTextStyle: .body)
        tf.adjustsFontForContentSizeCategory = true
        tf.returnKeyType   = .next
        tf.clearButtonMode = .whileEditing
        tf.heightAnchor.constraint(greaterThanOrEqualToConstant: 44).isActive = true
        return tf
    }()

    // Type picker
    private let typeSectionLabel: UILabel = {
        let lbl = UILabel()
        lbl.translatesAutoresizingMaskIntoConstraints = false
        lbl.text      = "Type"
        lbl.font      = UIFont.systemFont(ofSize: 14, weight: .semibold)
        lbl.textColor = .secondaryLabel
        return lbl
    }()

    private let typeSegmentedControl: UISegmentedControl = {
        let sc = UISegmentedControl(items: ["PDF", "Video", "URL", "Document"])
        sc.translatesAutoresizingMaskIntoConstraints = false
        sc.selectedSegmentIndex = 0
        sc.heightAnchor.constraint(greaterThanOrEqualToConstant: 44).isActive = true
        return sc
    }()

    // URL / Path field
    private let urlSectionLabel: UILabel = {
        let lbl = UILabel()
        lbl.translatesAutoresizingMaskIntoConstraints = false
        lbl.text      = "URL or File Path"
        lbl.font      = UIFont.systemFont(ofSize: 14, weight: .semibold)
        lbl.textColor = .secondaryLabel
        return lbl
    }()

    private let urlField: UITextField = {
        let tf = UITextField()
        tf.translatesAutoresizingMaskIntoConstraints = false
        tf.placeholder             = "https://example.com/resource.pdf"
        tf.borderStyle             = .roundedRect
        tf.font                    = UIFont.preferredFont(forTextStyle: .body)
        tf.adjustsFontForContentSizeCategory = true
        tf.keyboardType            = .URL
        tf.autocapitalizationType  = .none
        tf.autocorrectionType      = .no
        tf.returnKeyType           = .done
        tf.clearButtonMode         = .whileEditing
        tf.heightAnchor.constraint(greaterThanOrEqualToConstant: 44).isActive = true
        return tf
    }()

    // Order stepper
    private let orderSectionLabel: UILabel = {
        let lbl = UILabel()
        lbl.translatesAutoresizingMaskIntoConstraints = false
        lbl.text      = "Order"
        lbl.font      = UIFont.systemFont(ofSize: 14, weight: .semibold)
        lbl.textColor = .secondaryLabel
        return lbl
    }()

    private let orderValueLabel: UILabel = {
        let lbl = UILabel()
        lbl.translatesAutoresizingMaskIntoConstraints = false
        lbl.text          = "1"
        lbl.font          = UIFont.preferredFont(forTextStyle: .body)
        lbl.textColor     = .label
        lbl.textAlignment = .center
        lbl.widthAnchor.constraint(greaterThanOrEqualToConstant: 40).isActive = true
        return lbl
    }()

    private let orderStepper: UIStepper = {
        let s = UIStepper()
        s.translatesAutoresizingMaskIntoConstraints = false
        s.minimumValue = 1
        s.maximumValue = 999
        s.stepValue    = 1
        s.value        = 1
        return s
    }()

    // Validation message
    private let validationLabel: UILabel = {
        let lbl = UILabel()
        lbl.translatesAutoresizingMaskIntoConstraints = false
        lbl.text          = ""
        lbl.font          = UIFont.preferredFont(forTextStyle: .footnote)
        lbl.textColor     = .systemRed
        lbl.numberOfLines = 0
        lbl.isHidden      = true
        return lbl
    }()

    // Save button (bottom of form; nav bar also has one)
    private let saveButton: UIButton = {
        var config                 = UIButton.Configuration.filled()
        config.title               = "Save Resource"
        config.cornerStyle         = .medium
        config.baseBackgroundColor = UIColor(named: "AccentColor") ?? .systemBlue
        let btn                    = UIButton(configuration: config)
        btn.translatesAutoresizingMaskIntoConstraints = false
        btn.heightAnchor.constraint(greaterThanOrEqualToConstant: 50).isActive = true
        return btn
    }()

    private let activityIndicator: UIActivityIndicatorView = {
        let ai = UIActivityIndicatorView(style: .medium)
        ai.translatesAutoresizingMaskIntoConstraints = false
        ai.hidesWhenStopped = true
        return ai
    }()

    // MARK: - Init

    init(courseId: String, chapterId: String) {
        self.courseId  = courseId
        self.chapterId = chapterId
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
        navigationItem.largeTitleDisplayMode = .never
        setupNavigationBar()
        setupUI()
        setupConstraints()
        setupKeyboardDismiss()
        setupActions()
    }

    // MARK: - Navigation Bar

    private func setupNavigationBar() {
        navigationItem.rightBarButtonItem = UIBarButtonItem(
            title: "Save",
            style: .done,
            target: self,
            action: #selector(saveBarButtonTapped)
        )
    }

    // MARK: - Setup

    private func setupUI() {
        // Order row
        let orderRow = UIStackView(arrangedSubviews: [orderSectionLabel, orderValueLabel, orderStepper])
        orderRow.translatesAutoresizingMaskIntoConstraints = false
        orderRow.axis      = .horizontal
        orderRow.alignment = .center
        orderRow.spacing   = 12

        [
            titleSectionLabel,
            titleField,
            makeDivider(),
            typeSectionLabel,
            typeSegmentedControl,
            makeDivider(),
            urlSectionLabel,
            urlField,
            makeDivider(),
            orderRow,
            makeDivider(),
            validationLabel,
            saveButton,
            activityIndicator
        ].forEach { formStack.addArrangedSubview($0) }

        contentView.addSubview(formStack)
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

            formStack.topAnchor.constraint(equalTo: contentView.topAnchor, constant: 20),
            formStack.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 20),
            formStack.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -20),
            formStack.bottomAnchor.constraint(equalTo: contentView.bottomAnchor, constant: -40)
        ])
    }

    private func setupActions() {
        orderStepper.addTarget(self, action: #selector(stepperChanged), for: .valueChanged)
        saveButton.addTarget(self, action: #selector(saveBarButtonTapped), for: .touchUpInside)
        typeSegmentedControl.addTarget(self, action: #selector(typeChanged), for: .valueChanged)
    }

    // MARK: - Actions

    @objc private func stepperChanged() {
        orderValueLabel.text = "\(Int(orderStepper.value))"
    }

    @objc private func typeChanged() {
        // Update URL field placeholder based on selected type
        let index = typeSegmentedControl.selectedSegmentIndex
        guard index < ResourceEditorViewController.resourceTypes.count else { return }
        let type = ResourceEditorViewController.resourceTypes[index]
        switch type {
        case .pdf:
            urlField.placeholder = "https://example.com/file.pdf or /local/path/file.pdf"
            urlField.keyboardType = .URL
        case .mp4:
            urlField.placeholder = "https://example.com/video.mp4 or /local/path/video.mp4"
            urlField.keyboardType = .URL
        case .url:
            urlField.placeholder = "https://example.com"
            urlField.keyboardType = .URL
        case .docx:
            urlField.placeholder = "https://example.com/file.docx or /local/path/file.docx"
            urlField.keyboardType = .URL
        }
        urlField.reloadInputViews()
    }

    @objc private func saveBarButtonTapped() {
        view.endEditing(true)

        let titleText = titleField.text?.trimmingCharacters(in: .whitespaces) ?? ""
        let urlText   = urlField.text?.trimmingCharacters(in: .whitespaces) ?? ""

        // Validation
        var errors: [String] = []
        if titleText.isEmpty { errors.append("Title is required.") }
        if urlText.isEmpty   { errors.append("URL or file path is required.") }

        if !errors.isEmpty {
            validationLabel.text    = errors.joined(separator: "\n")
            validationLabel.isHidden = false
            return
        }
        validationLabel.isHidden = true

        // Determine ResourceType from segmented control
        let selectedIndex = typeSegmentedControl.selectedSegmentIndex
        let resourceType  = ResourceEditorViewController.resourceTypes[
            min(selectedIndex, ResourceEditorViewController.resourceTypes.count - 1)
        ]

        // Decide whether the value goes in filePath or urlReference
        let isLocalPath = urlText.hasPrefix("/")
        let filePath: String?
        let urlReference: String?

        switch resourceType {
        case .url:
            // Pure URL type always uses urlReference regardless of path prefix
            filePath     = nil
            urlReference = urlText
        default:
            if isLocalPath {
                filePath     = urlText
                urlReference = nil
            } else {
                filePath     = nil
                urlReference = urlText
            }
        }

        setSaving(true)

        do {
            _ = try CourseRepository.shared.addResource(
                toCourse: courseId,
                chapterId: chapterId,
                title: titleText,
                type: resourceType,
                filePath: filePath,
                urlReference: urlReference
            )
            setSaving(false)
            showSuccessAndPop()
        } catch {
            setSaving(false)
            showAlert(title: "Save Failed", message: error.localizedDescription)
        }
    }

    // MARK: - Helpers

    private func setSaving(_ saving: Bool) {
        if saving {
            activityIndicator.startAnimating()
        } else {
            activityIndicator.stopAnimating()
        }
        saveButton.isEnabled = !saving
        navigationItem.rightBarButtonItem?.isEnabled = !saving
        view.isUserInteractionEnabled = !saving
        UIView.animate(withDuration: 0.2) {
            self.saveButton.alpha = saving ? 0.6 : 1.0
        }
    }

    private func showSuccessAndPop() {
        let alert = UIAlertController(title: "Saved",
                                      message: "Resource added successfully.",
                                      preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "OK", style: .default) { [weak self] _ in
            self?.navigationController?.popViewController(animated: true)
        })
        present(alert, animated: true)
    }

    private func showAlert(title: String, message: String) {
        let alert = UIAlertController(title: title, message: message, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "OK", style: .default))
        present(alert, animated: true)
    }

    private func makeDivider() -> UIView {
        let v = UIView()
        v.translatesAutoresizingMaskIntoConstraints = false
        v.backgroundColor = .separator
        v.heightAnchor.constraint(equalToConstant: 0.5).isActive = true
        return v
    }

    private func setupKeyboardDismiss() {
        let tap = UITapGestureRecognizer(target: view, action: #selector(UIView.endEditing(_:)))
        tap.cancelsTouchesInView = false
        view.addGestureRecognizer(tap)

        NotificationCenter.default.addObserver(
            self,
            selector: #selector(keyboardWillShow(_:)),
            name: UIResponder.keyboardWillShowNotification,
            object: nil
        )
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(keyboardWillHide(_:)),
            name: UIResponder.keyboardWillHideNotification,
            object: nil
        )
    }

    @objc private func keyboardWillShow(_ notification: Notification) {
        guard let frame = notification.userInfo?[UIResponder.keyboardFrameEndUserInfoKey] as? CGRect else { return }
        scrollView.contentInset.bottom = frame.height + 16
        scrollView.verticalScrollIndicatorInsets.bottom = frame.height
    }

    @objc private func keyboardWillHide(_ notification: Notification) {
        scrollView.contentInset.bottom = 0
        scrollView.verticalScrollIndicatorInsets.bottom = 0
    }
}
