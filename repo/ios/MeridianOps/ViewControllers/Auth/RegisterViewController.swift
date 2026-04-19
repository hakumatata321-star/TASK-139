import UIKit
import RxSwift
import RxCocoa

final class RegisterViewController: UIViewController {

    // MARK: - ViewModel

    private let viewModel: RegisterViewModel

    // MARK: - Dispose Bag

    private let disposeBag = DisposeBag()

    // MARK: - Security Questions Data

    private static let availableQuestions: [String] = [
        "What is the name of your first pet?",
        "What city were you born in?",
        "What is your mother's maiden name?",
        "What was the name of your first school?",
        "What is your oldest sibling's middle name?",
        "What was the make of your first car?"
    ]

    /// Current selections: [selectedQuestionIndex] for each of the 3 question pickers
    private var selectedQuestionIndices: [Int] = [0, 1, 2]
    private var securityAnswers: [String]       = ["", "", ""]

    // Active picker tag
    private var activePickerTag: Int = 0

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

    private let titleLabel: UILabel = {
        let lbl = UILabel()
        lbl.translatesAutoresizingMaskIntoConstraints = false
        lbl.text                              = "Create Account"
        lbl.font                              = UIFont.systemFont(ofSize: 28, weight: .bold)
        lbl.adjustsFontForContentSizeCategory = true
        lbl.textColor                         = .label
        lbl.accessibilityTraits               = .header
        return lbl
    }()

    // Account fields
    private let usernameField   = RegisterViewController.makeTextField(placeholder: "Username",       contentType: .username)
    private let passwordField   = RegisterViewController.makeSecureField(placeholder: "Password")
    private let confirmField    = RegisterViewController.makeSecureField(placeholder: "Confirm Password")
    private let ouField         = RegisterViewController.makeTextField(placeholder: "Organizational Unit", contentType: .organizationName)

    // Password complexity indicator
    private let complexityStack: UIStackView = {
        let sv = UIStackView()
        sv.translatesAutoresizingMaskIntoConstraints = false
        sv.axis    = .vertical
        sv.spacing = 4
        return sv
    }()

    private let complexityTitleLabel: UILabel = {
        let lbl = UILabel()
        lbl.text      = "Password requirements:"
        lbl.font      = UIFont.preferredFont(forTextStyle: .caption1)
        lbl.textColor = .secondaryLabel
        lbl.adjustsFontForContentSizeCategory = true
        return lbl
    }()

    private var ruleLabels: [UILabel] = []

    // Role segment
    private let roleSectionLabel = RegisterViewController.makeSectionLabel("Role")
    private let roleSegment: UISegmentedControl = {
        let sc = UISegmentedControl(items: ["Standard User", "Content Editor"])
        sc.translatesAutoresizingMaskIntoConstraints = false
        sc.selectedSegmentIndex = 0
        return sc
    }()

    // Security questions
    private let sqSectionLabel = RegisterViewController.makeSectionLabel("Security Questions")

    private var questionButtons: [UIButton]      = []
    private var questionAnswerFields: [UITextField] = []
    private var questionPicker: UIPickerView!
    private var pickerToolbar: UIToolbar!
    private var pickerInputField: UITextField!

    // Passwords match indicator
    private let passwordsMatchLabel: UILabel = {
        let lbl = UILabel()
        lbl.translatesAutoresizingMaskIntoConstraints = false
        lbl.font                              = UIFont.preferredFont(forTextStyle: .caption1)
        lbl.adjustsFontForContentSizeCategory = true
        lbl.text                              = " "
        lbl.isAccessibilityElement            = true
        return lbl
    }()

    // Register button
    private let registerButton: UIButton = {
        var config                    = UIButton.Configuration.filled()
        config.title                  = "Create Account"
        config.cornerStyle            = .medium
        config.baseBackgroundColor    = UIColor(named: "AccentColor") ?? .systemBlue
        let btn                       = UIButton(configuration: config)
        btn.translatesAutoresizingMaskIntoConstraints = false
        btn.isEnabled                 = false
        btn.alpha                     = 0.5
        btn.accessibilityLabel        = "Create account"
        return btn
    }()

    private let activityIndicator: UIActivityIndicatorView = {
        let ai = UIActivityIndicatorView(style: .medium)
        ai.translatesAutoresizingMaskIntoConstraints = false
        ai.hidesWhenStopped = true
        return ai
    }()

    private let formStack: UIStackView = {
        let sv = UIStackView()
        sv.translatesAutoresizingMaskIntoConstraints = false
        sv.axis    = .vertical
        sv.spacing = 16
        return sv
    }()

    // MARK: - Init

    init(viewModel: RegisterViewModel) {
        self.viewModel = viewModel
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) not supported") }

    // MARK: - Lifecycle

    override func loadView() {
        super.loadView()
        view.backgroundColor = .systemBackground
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "Register"
        navigationItem.largeTitleDisplayMode = .never
        setupUI()
        setupConstraints()
        setupKeyboard()
        bindViewModel()
    }

    // MARK: - Factory helpers

    private static func makeTextField(placeholder: String,
                                      contentType: UITextContentType? = nil) -> UITextField {
        let tf = UITextField()
        tf.translatesAutoresizingMaskIntoConstraints = false
        tf.placeholder             = placeholder
        tf.borderStyle             = .roundedRect
        tf.autocapitalizationType  = .none
        tf.autocorrectionType      = .no
        tf.font                    = UIFont.preferredFont(forTextStyle: .body)
        tf.adjustsFontForContentSizeCategory = true
        tf.returnKeyType           = .next
        if let ct = contentType { tf.textContentType = ct }
        tf.heightAnchor.constraint(greaterThanOrEqualToConstant: 44).isActive = true
        return tf
    }

    private static func makeSecureField(placeholder: String) -> UITextField {
        let tf = makeTextField(placeholder: placeholder, contentType: .password)
        tf.isSecureTextEntry = true
        return tf
    }

    private static func makeSectionLabel(_ text: String) -> UILabel {
        let lbl = UILabel()
        lbl.text                              = text
        lbl.font                              = UIFont.systemFont(ofSize: 15, weight: .semibold)
        lbl.adjustsFontForContentSizeCategory = true
        lbl.textColor                         = .label
        return lbl
    }

    // MARK: - Setup

    private func setupUI() {
        setupPasswordComplexityIndicator()
        setupQuestionPicker()
        setupSecurityQuestionRows()

        formStack.addArrangedSubview(titleLabel)
        formStack.setCustomSpacing(24, after: titleLabel)
        formStack.addArrangedSubview(usernameField)
        formStack.addArrangedSubview(passwordField)
        formStack.addArrangedSubview(complexityStack)
        formStack.addArrangedSubview(confirmField)
        formStack.addArrangedSubview(passwordsMatchLabel)
        formStack.setCustomSpacing(24, after: passwordsMatchLabel)
        formStack.addArrangedSubview(roleSectionLabel)
        formStack.addArrangedSubview(roleSegment)
        formStack.addArrangedSubview(ouField)
        formStack.setCustomSpacing(24, after: ouField)
        formStack.addArrangedSubview(sqSectionLabel)

        for i in 0..<3 {
            let qStack = UIStackView(arrangedSubviews: [questionButtons[i], questionAnswerFields[i]])
            qStack.axis    = .vertical
            qStack.spacing = 8
            formStack.addArrangedSubview(qStack)
        }

        formStack.setCustomSpacing(32, after: formStack.arrangedSubviews.last!)
        formStack.addArrangedSubview(registerButton)
        formStack.addArrangedSubview(activityIndicator)

        registerButton.heightAnchor.constraint(greaterThanOrEqualToConstant: 50).isActive = true

        contentView.addSubview(formStack)
        scrollView.addSubview(contentView)
        view.addSubview(scrollView)
    }

    private func setupPasswordComplexityIndicator() {
        complexityStack.addArrangedSubview(complexityTitleLabel)

        let ruleTexts = [
            "At least 10 characters",
            "At least one uppercase letter",
            "At least one lowercase letter",
            "At least one number",
            "At least one special character"
        ]

        ruleTexts.forEach { text in
            let lbl = UILabel()
            lbl.font                              = UIFont.preferredFont(forTextStyle: .caption1)
            lbl.adjustsFontForContentSizeCategory = true
            lbl.textColor                         = .systemGreen
            lbl.text                              = "  \u{2713}  \(text)"
            complexityStack.addArrangedSubview(lbl)
            ruleLabels.append(lbl)
        }
    }

    private func setupQuestionPicker() {
        // Hidden text field to host the picker
        pickerInputField = UITextField(frame: .zero)
        view.addSubview(pickerInputField)

        questionPicker = UIPickerView()
        questionPicker.dataSource = self
        questionPicker.delegate   = self

        pickerToolbar = UIToolbar()
        pickerToolbar.sizeToFit()
        let doneItem  = UIBarButtonItem(barButtonSystemItem: .done,
                                        target: self,
                                        action: #selector(pickerDone))
        let flexSpace = UIBarButtonItem(barButtonSystemItem: .flexibleSpace, target: nil, action: nil)
        pickerToolbar.items = [flexSpace, doneItem]

        pickerInputField.inputView        = questionPicker
        pickerInputField.inputAccessoryView = pickerToolbar
    }

    private func setupSecurityQuestionRows() {
        for i in 0..<3 {
            let questionTitle = RegisterViewController.availableQuestions[selectedQuestionIndices[i]]
            let btn = UIButton(type: .system)
            btn.translatesAutoresizingMaskIntoConstraints = false
            btn.setTitle(questionTitle, for: .normal)
            btn.contentHorizontalAlignment = .left
            btn.titleLabel?.font           = UIFont.preferredFont(forTextStyle: .callout)
            btn.titleLabel?.numberOfLines  = 2
            btn.tag                        = i
            btn.heightAnchor.constraint(greaterThanOrEqualToConstant: 44).isActive = true
            btn.addTarget(self, action: #selector(questionButtonTapped(_:)), for: .touchUpInside)
            btn.accessibilityLabel = "Select security question \(i + 1)"
            questionButtons.append(btn)

            let tf = RegisterViewController.makeTextField(placeholder: "Answer \(i + 1)")
            tf.autocapitalizationType = .none
            tf.tag                    = 100 + i
            tf.delegate               = self
            tf.addTarget(self, action: #selector(answerFieldChanged(_:)), for: .editingChanged)
            questionAnswerFields.append(tf)
        }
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

            formStack.topAnchor.constraint(equalTo: contentView.topAnchor, constant: 24),
            formStack.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 24),
            formStack.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -24),
            formStack.bottomAnchor.constraint(equalTo: contentView.bottomAnchor, constant: -40)
        ])
    }

    // MARK: - Keyboard

    private func setupKeyboard() {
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

    // MARK: - Picker Actions

    @objc private func questionButtonTapped(_ sender: UIButton) {
        activePickerTag = sender.tag
        let currentSelection = selectedQuestionIndices[activePickerTag]
        questionPicker.selectRow(currentSelection, inComponent: 0, animated: false)
        pickerInputField.becomeFirstResponder()
    }

    @objc private func pickerDone() {
        let row = questionPicker.selectedRow(inComponent: 0)
        selectedQuestionIndices[activePickerTag] = row
        questionButtons[activePickerTag].setTitle(
            RegisterViewController.availableQuestions[row], for: .normal
        )
        pickerInputField.resignFirstResponder()
        updateSecurityQuestionsVM()
    }

    @objc private func answerFieldChanged(_ sender: UITextField) {
        let index = sender.tag - 100
        securityAnswers[index] = sender.text ?? ""
        updateSecurityQuestionsVM()
    }

    private func updateSecurityQuestionsVM() {
        let pairs: [SecurityQuestionAnswer] = (0..<3).map { i in
            SecurityQuestionAnswer(
                questionId: String(selectedQuestionIndices[i]),
                answer: securityAnswers[i]
            )
        }
        viewModel.securityQuestions.accept(pairs)
    }

    // MARK: - ViewModel Binding

    private func bindViewModel() {
        // Inputs
        usernameField.rx.text.orEmpty
            .bind(to: viewModel.username)
            .disposed(by: disposeBag)

        passwordField.rx.text.orEmpty
            .bind(to: viewModel.password)
            .disposed(by: disposeBag)

        confirmField.rx.text.orEmpty
            .bind(to: viewModel.confirmPassword)
            .disposed(by: disposeBag)

        ouField.rx.text.orEmpty
            .bind(to: viewModel.organizationalUnit)
            .disposed(by: disposeBag)

        roleSegment.rx.selectedSegmentIndex
            .map { index -> UserRole? in
                switch index {
                case 0: return .standardUser
                case 1: return .contentEditor
                default: return nil
                }
            }
            .bind(to: viewModel.selectedRole)
            .disposed(by: disposeBag)

        registerButton.rx.tap
            .bind(to: viewModel.registerTapped)
            .disposed(by: disposeBag)

        // Outputs — can register
        viewModel.canRegister
            .drive(onNext: { [weak self] canRegister in
                self?.registerButton.isEnabled = canRegister
                UIView.animate(withDuration: 0.2) {
                    self?.registerButton.alpha = canRegister ? 1.0 : 0.5
                }
            })
            .disposed(by: disposeBag)

        // Outputs — password complexity
        viewModel.passwordValidationErrors
            .drive(onNext: { [weak self] failedRules in
                guard let self = self else { return }
                let ruleTexts = [
                    "At least 10 characters",
                    "At least one uppercase letter",
                    "At least one lowercase letter",
                    "At least one number",
                    "At least one special character"
                ]
                for (index, lbl) in self.ruleLabels.enumerated() {
                    let failing = failedRules.contains { $0.description == ruleTexts[index] }
                    lbl.textColor = failing ? .systemRed : .systemGreen
                    lbl.text = "  \(failing ? "\u{2717}" : "\u{2713}")  \(ruleTexts[index])"
                }
            })
            .disposed(by: disposeBag)

        // Outputs — passwords match
        Observable.combineLatest(
            passwordField.rx.text.orEmpty,
            confirmField.rx.text.orEmpty
        ) { pass, confirm -> (String, Bool) in
            let match = pass == confirm || confirm.isEmpty
            return (confirm.isEmpty ? " " : (match ? "Passwords match" : "Passwords do not match"), match)
        }
        .observe(on: MainScheduler.instance)
        .subscribe(onNext: { [weak self] (text, match) in
            self?.passwordsMatchLabel.text      = text
            self?.passwordsMatchLabel.textColor = match ? .systemGreen : .systemRed
        })
        .disposed(by: disposeBag)

        // Outputs — loading
        viewModel.isLoading
            .drive(activityIndicator.rx.isAnimating)
            .disposed(by: disposeBag)

        viewModel.isLoading
            .drive(onNext: { [weak self] loading in
                self?.registerButton.isEnabled = !loading
                self?.view.isUserInteractionEnabled = !loading
            })
            .disposed(by: disposeBag)

        // Outputs — success
        viewModel.registerSuccess
            .observe(on: MainScheduler.instance)
            .subscribe(onNext: { [weak self] in
                let alert = UIAlertController(
                    title: "Account Created",
                    message: "Your account has been created. Please sign in.",
                    preferredStyle: .alert
                )
                alert.addAction(UIAlertAction(title: "OK", style: .default) { [weak self] _ in
                    self?.navigationController?.popViewController(animated: true)
                })
                self?.present(alert, animated: true)
            })
            .disposed(by: disposeBag)

        // Outputs — error
        viewModel.registerError
            .observe(on: MainScheduler.instance)
            .subscribe(onNext: { [weak self] message in
                let alert = UIAlertController(title: "Registration Failed", message: message, preferredStyle: .alert)
                alert.addAction(UIAlertAction(title: "OK", style: .default))
                self?.present(alert, animated: true)
            })
            .disposed(by: disposeBag)
    }
}

// MARK: - UIPickerViewDataSource / Delegate

extension RegisterViewController: UIPickerViewDataSource, UIPickerViewDelegate {
    func numberOfComponents(in pickerView: UIPickerView) -> Int { 1 }

    func pickerView(_ pickerView: UIPickerView, numberOfRowsInComponent component: Int) -> Int {
        RegisterViewController.availableQuestions.count
    }

    func pickerView(_ pickerView: UIPickerView, titleForRow row: Int, forComponent component: Int) -> String? {
        RegisterViewController.availableQuestions[row]
    }
}

// MARK: - UITextFieldDelegate

extension RegisterViewController: UITextFieldDelegate {
    func textFieldShouldReturn(_ textField: UITextField) -> Bool {
        textField.resignFirstResponder()
        return true
    }
}
