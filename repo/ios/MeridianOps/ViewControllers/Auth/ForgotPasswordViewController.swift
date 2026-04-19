import UIKit
import RxSwift
import RxCocoa

final class ForgotPasswordViewController: UIViewController {

    // MARK: - ViewModel

    private let viewModel: ForgotPasswordViewModel

    // MARK: - Dispose Bag

    private let disposeBag = DisposeBag()

    // MARK: - Fetched Questions

    private var fetchedQuestions: [SecurityQuestion] = []

    // MARK: - UI Elements — Step Indicator

    private let stepIndicatorView: UIView = {
        let v = UIView()
        v.translatesAutoresizingMaskIntoConstraints = false
        return v
    }()

    private let stepLabels: [UILabel] = {
        let texts = ["1\nUsername", "2\nVerify", "3\nReset"]
        return texts.map { text in
            let lbl = UILabel()
            lbl.text                              = text
            lbl.font                              = UIFont.preferredFont(forTextStyle: .caption1)
            lbl.adjustsFontForContentSizeCategory = true
            lbl.textAlignment                     = .center
            lbl.numberOfLines                     = 2
            return lbl
        }
    }()

    private let stepDots: [UIView] = (0..<3).map { _ in
        let v = UIView()
        v.translatesAutoresizingMaskIntoConstraints = false
        v.layer.cornerRadius = 10
        v.backgroundColor    = .systemGray4
        v.widthAnchor.constraint(equalToConstant: 20).isActive  = true
        v.heightAnchor.constraint(equalToConstant: 20).isActive = true
        return v
    }

    // MARK: - UI Elements — Container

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

    private let stepTitleLabel: UILabel = {
        let lbl = UILabel()
        lbl.translatesAutoresizingMaskIntoConstraints = false
        lbl.font                              = UIFont.systemFont(ofSize: 22, weight: .bold)
        lbl.adjustsFontForContentSizeCategory = true
        lbl.textColor                         = .label
        lbl.numberOfLines                     = 2
        lbl.accessibilityTraits               = .header
        return lbl
    }()

    // MARK: Step 1 — Username

    private let step1Container: UIView = {
        let v = UIView()
        v.translatesAutoresizingMaskIntoConstraints = false
        return v
    }()

    private let usernameField: UITextField = {
        let tf = UITextField()
        tf.translatesAutoresizingMaskIntoConstraints = false
        tf.placeholder             = "Username"
        tf.borderStyle             = .roundedRect
        tf.autocapitalizationType  = .none
        tf.autocorrectionType      = .no
        tf.returnKeyType           = .done
        tf.textContentType         = .username
        tf.font                    = UIFont.preferredFont(forTextStyle: .body)
        tf.adjustsFontForContentSizeCategory = true
        tf.heightAnchor.constraint(greaterThanOrEqualToConstant: 44).isActive = true
        return tf
    }()

    // MARK: Step 2 — Security Questions

    private let step2Container: UIView = {
        let v = UIView()
        v.translatesAutoresizingMaskIntoConstraints = false
        v.isHidden = true
        return v
    }()

    private let questionsStack: UIStackView = {
        let sv = UIStackView()
        sv.translatesAutoresizingMaskIntoConstraints = false
        sv.axis    = .vertical
        sv.spacing = 16
        return sv
    }()

    private var questionAnswerFields: [UITextField] = []

    // MARK: Step 3 — New Password

    private let step3Container: UIView = {
        let v = UIView()
        v.translatesAutoresizingMaskIntoConstraints = false
        v.isHidden = true
        return v
    }()

    private let newPasswordField: UITextField = {
        let tf = UITextField()
        tf.translatesAutoresizingMaskIntoConstraints = false
        tf.placeholder             = "New Password"
        tf.borderStyle             = .roundedRect
        tf.isSecureTextEntry       = true
        tf.autocapitalizationType  = .none
        tf.autocorrectionType      = .no
        tf.returnKeyType           = .next
        tf.textContentType         = .newPassword
        tf.font                    = UIFont.preferredFont(forTextStyle: .body)
        tf.adjustsFontForContentSizeCategory = true
        tf.heightAnchor.constraint(greaterThanOrEqualToConstant: 44).isActive = true
        return tf
    }()

    private let confirmPasswordField: UITextField = {
        let tf = UITextField()
        tf.translatesAutoresizingMaskIntoConstraints = false
        tf.placeholder             = "Confirm New Password"
        tf.borderStyle             = .roundedRect
        tf.isSecureTextEntry       = true
        tf.autocapitalizationType  = .none
        tf.autocorrectionType      = .no
        tf.returnKeyType           = .done
        tf.textContentType         = .newPassword
        tf.font                    = UIFont.preferredFont(forTextStyle: .body)
        tf.adjustsFontForContentSizeCategory = true
        tf.heightAnchor.constraint(greaterThanOrEqualToConstant: 44).isActive = true
        return tf
    }()

    private let confirmMatchLabel: UILabel = {
        let lbl = UILabel()
        lbl.translatesAutoresizingMaskIntoConstraints = false
        lbl.font                              = UIFont.preferredFont(forTextStyle: .caption1)
        lbl.adjustsFontForContentSizeCategory = true
        lbl.text                              = " "
        return lbl
    }()

    // MARK: Shared

    private let submitButton: UIButton = {
        var config                 = UIButton.Configuration.filled()
        config.title               = "Continue"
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

    private let mainStack: UIStackView = {
        let sv = UIStackView()
        sv.translatesAutoresizingMaskIntoConstraints = false
        sv.axis    = .vertical
        sv.spacing = 20
        return sv
    }()

    // MARK: - Init

    init(viewModel: ForgotPasswordViewModel) {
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
        title = "Forgot Password"
        navigationItem.largeTitleDisplayMode = .never
        setupUI()
        setupConstraints()
        setupKeyboard()
        bindViewModel()
    }

    // MARK: - Setup

    private func setupUI() {
        setupStepIndicator()
        setupStep1()
        setupStep3()

        mainStack.addArrangedSubview(stepIndicatorView)
        mainStack.addArrangedSubview(stepTitleLabel)
        mainStack.addArrangedSubview(step1Container)
        mainStack.addArrangedSubview(step2Container)
        mainStack.addArrangedSubview(step3Container)
        mainStack.addArrangedSubview(submitButton)
        mainStack.addArrangedSubview(activityIndicator)

        contentView.addSubview(mainStack)
        scrollView.addSubview(contentView)
        view.addSubview(scrollView)
    }

    private func setupStepIndicator() {
        let dotStack = UIStackView()
        dotStack.translatesAutoresizingMaskIntoConstraints = false
        dotStack.axis      = .horizontal
        dotStack.alignment = .center
        dotStack.spacing   = 24

        let labelStack = UIStackView()
        labelStack.translatesAutoresizingMaskIntoConstraints = false
        labelStack.axis         = .horizontal
        labelStack.distribution = .fillEqually

        for (i, dot) in stepDots.enumerated() {
            dotStack.addArrangedSubview(dot)
            labelStack.addArrangedSubview(stepLabels[i])
            stepLabels[i].translatesAutoresizingMaskIntoConstraints = false

            // Add connector line between dots
            if i < stepDots.count - 1 {
                let line = UIView()
                line.translatesAutoresizingMaskIntoConstraints = false
                line.backgroundColor = .systemGray4
                line.heightAnchor.constraint(equalToConstant: 2).isActive  = true
                line.widthAnchor.constraint(equalToConstant: 40).isActive  = true
                dotStack.addArrangedSubview(line)
            }
        }

        let outerStack = UIStackView(arrangedSubviews: [dotStack, labelStack])
        outerStack.translatesAutoresizingMaskIntoConstraints = false
        outerStack.axis    = .vertical
        outerStack.spacing = 6
        outerStack.alignment = .center

        stepIndicatorView.addSubview(outerStack)
        NSLayoutConstraint.activate([
            outerStack.topAnchor.constraint(equalTo: stepIndicatorView.topAnchor),
            outerStack.bottomAnchor.constraint(equalTo: stepIndicatorView.bottomAnchor),
            outerStack.centerXAnchor.constraint(equalTo: stepIndicatorView.centerXAnchor),
            outerStack.leadingAnchor.constraint(greaterThanOrEqualTo: stepIndicatorView.leadingAnchor),
            outerStack.trailingAnchor.constraint(lessThanOrEqualTo: stepIndicatorView.trailingAnchor)
        ])
    }

    private func setupStep1() {
        let stack = UIStackView(arrangedSubviews: [usernameField])
        stack.translatesAutoresizingMaskIntoConstraints = false
        stack.axis    = .vertical
        stack.spacing = 12

        step1Container.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: step1Container.topAnchor),
            stack.bottomAnchor.constraint(equalTo: step1Container.bottomAnchor),
            stack.leadingAnchor.constraint(equalTo: step1Container.leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: step1Container.trailingAnchor)
        ])
    }

    private func setupStep3() {
        let step3Stack = UIStackView(arrangedSubviews: [newPasswordField, confirmPasswordField, confirmMatchLabel])
        step3Stack.translatesAutoresizingMaskIntoConstraints = false
        step3Stack.axis    = .vertical
        step3Stack.spacing = 12

        step3Container.addSubview(step3Stack)
        NSLayoutConstraint.activate([
            step3Stack.topAnchor.constraint(equalTo: step3Container.topAnchor),
            step3Stack.bottomAnchor.constraint(equalTo: step3Container.bottomAnchor),
            step3Stack.leadingAnchor.constraint(equalTo: step3Container.leadingAnchor),
            step3Stack.trailingAnchor.constraint(equalTo: step3Container.trailingAnchor)
        ])

        step2Container.addSubview(questionsStack)
        NSLayoutConstraint.activate([
            questionsStack.topAnchor.constraint(equalTo: step2Container.topAnchor),
            questionsStack.bottomAnchor.constraint(equalTo: step2Container.bottomAnchor),
            questionsStack.leadingAnchor.constraint(equalTo: step2Container.leadingAnchor),
            questionsStack.trailingAnchor.constraint(equalTo: step2Container.trailingAnchor)
        ])

        // Bind confirm password match
        Observable.combineLatest(
            newPasswordField.rx.text.orEmpty,
            confirmPasswordField.rx.text.orEmpty
        ) { pass, confirm -> (String, Bool) in
            guard !confirm.isEmpty else { return (" ", true) }
            let match = pass == confirm
            return (match ? "Passwords match" : "Passwords do not match", match)
        }
        .observe(on: MainScheduler.instance)
        .subscribe(onNext: { [weak self] (text, match) in
            self?.confirmMatchLabel.text      = text
            self?.confirmMatchLabel.textColor = match ? .systemGreen : .systemRed
        })
        .disposed(by: disposeBag)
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

            mainStack.topAnchor.constraint(equalTo: contentView.topAnchor, constant: 24),
            mainStack.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 24),
            mainStack.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -24),
            mainStack.bottomAnchor.constraint(equalTo: contentView.bottomAnchor, constant: -40)
        ])
    }

    // MARK: - Keyboard

    private func setupKeyboard() {
        let tap = UITapGestureRecognizer(target: view, action: #selector(UIView.endEditing(_:)))
        tap.cancelsTouchesInView = false
        view.addGestureRecognizer(tap)

        NotificationCenter.default.addObserver(self, selector: #selector(keyboardWillShow(_:)),
                                               name: UIResponder.keyboardWillShowNotification, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(keyboardWillHide(_:)),
                                               name: UIResponder.keyboardWillHideNotification, object: nil)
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

    // MARK: - Step UI Transitions

    private func transition(to step: ForgotPasswordViewModel.ForgotPasswordStep) {
        let accentColor = UIColor(named: "AccentColor") ?? .systemBlue

        UIView.animate(withDuration: 0.25) {
            switch step {
            case .enterUsername:
                self.stepTitleLabel.text = "Enter your username"
                self.step1Container.isHidden = false
                self.step2Container.isHidden = true
                self.step3Container.isHidden = true
                self.submitButton.configuration?.title = "Continue"
                self.stepDots[0].backgroundColor = accentColor
                self.stepDots[1].backgroundColor = .systemGray4
                self.stepDots[2].backgroundColor = .systemGray4

            case .answerQuestions:
                self.stepTitleLabel.text = "Answer security questions"
                self.step1Container.isHidden = true
                self.step2Container.isHidden = false
                self.step3Container.isHidden = true
                self.submitButton.configuration?.title = "Verify"
                self.stepDots[0].backgroundColor = accentColor
                self.stepDots[1].backgroundColor = accentColor
                self.stepDots[2].backgroundColor = .systemGray4

            case .resetPassword:
                self.stepTitleLabel.text = "Set a new password"
                self.step1Container.isHidden = true
                self.step2Container.isHidden = true
                self.step3Container.isHidden = false
                self.submitButton.configuration?.title = "Reset Password"
                self.stepDots[0].backgroundColor = accentColor
                self.stepDots[1].backgroundColor = accentColor
                self.stepDots[2].backgroundColor = accentColor
            }
        }
    }

    private func populateQuestions(_ questions: [SecurityQuestion]) {
        fetchedQuestions = questions
        questionsStack.arrangedSubviews.forEach { $0.removeFromSuperview() }
        questionAnswerFields.removeAll()

        for (i, question) in questions.prefix(3).enumerated() {
            let qLabel = UILabel()
            qLabel.text                              = question.questionText
            qLabel.font                              = UIFont.preferredFont(forTextStyle: .callout)
            qLabel.adjustsFontForContentSizeCategory = true
            qLabel.numberOfLines                     = 0
            qLabel.textColor                         = .label

            let tf = UITextField()
            tf.translatesAutoresizingMaskIntoConstraints = false
            tf.placeholder             = "Answer \(i + 1)"
            tf.borderStyle             = .roundedRect
            tf.autocapitalizationType  = .none
            tf.autocorrectionType      = .no
            tf.returnKeyType           = .next
            tf.font                    = UIFont.preferredFont(forTextStyle: .body)
            tf.adjustsFontForContentSizeCategory = true
            tf.heightAnchor.constraint(greaterThanOrEqualToConstant: 44).isActive = true
            tf.tag = i
            tf.delegate = self
            tf.addTarget(self, action: #selector(answerChanged(_:)), for: .editingChanged)
            questionAnswerFields.append(tf)

            let rowStack = UIStackView(arrangedSubviews: [qLabel, tf])
            rowStack.axis    = .vertical
            rowStack.spacing = 8
            questionsStack.addArrangedSubview(rowStack)
        }

        updateAnswersVM()
    }

    @objc private func answerChanged(_ sender: UITextField) {
        updateAnswersVM()
    }

    private func updateAnswersVM() {
        let pairs = fetchedQuestions.prefix(3).enumerated().map { (i, question) in
            (questionId: String(question.questionId),
             answer: questionAnswerFields.indices.contains(i) ? (questionAnswerFields[i].text ?? "") : "")
        }
        viewModel.questionAnswers.accept(pairs.map { (questionId: $0.questionId, answer: $0.answer) })
    }

    // MARK: - ViewModel Binding

    private func bindViewModel() {
        // Step 1 username input
        usernameField.rx.text.orEmpty
            .bind(to: viewModel.username)
            .disposed(by: disposeBag)

        // Step 3 password input
        newPasswordField.rx.text.orEmpty
            .bind(to: viewModel.newPassword)
            .disposed(by: disposeBag)

        // Submit button
        submitButton.rx.tap
            .bind(to: viewModel.submitTapped)
            .disposed(by: disposeBag)

        // Step transitions
        viewModel.currentStep
            .drive(onNext: { [weak self] step in
                self?.transition(to: step)
            })
            .disposed(by: disposeBag)

        // Security questions received
        viewModel.securityQuestions
            .observe(on: MainScheduler.instance)
            .subscribe(onNext: { [weak self] questions in
                self?.populateQuestions(questions)
            })
            .disposed(by: disposeBag)

        // Loading state
        viewModel.isLoading
            .drive(activityIndicator.rx.isAnimating)
            .disposed(by: disposeBag)

        viewModel.isLoading
            .drive(onNext: { [weak self] loading in
                self?.submitButton.isEnabled        = !loading
                self?.view.isUserInteractionEnabled = !loading
                UIView.animate(withDuration: 0.2) {
                    self?.submitButton.alpha = loading ? 0.6 : 1.0
                }
            })
            .disposed(by: disposeBag)

        // Success
        viewModel.resetSuccess
            .observe(on: MainScheduler.instance)
            .subscribe(onNext: { [weak self] in
                let alert = UIAlertController(
                    title: "Password Reset",
                    message: "Your password has been reset. Please sign in with your new password.",
                    preferredStyle: .alert
                )
                alert.addAction(UIAlertAction(title: "Sign In", style: .default) { [weak self] _ in
                    self?.navigationController?.popViewController(animated: true)
                })
                self?.present(alert, animated: true)
            })
            .disposed(by: disposeBag)

        // Error
        viewModel.resetError
            .observe(on: MainScheduler.instance)
            .subscribe(onNext: { [weak self] message in
                let alert = UIAlertController(title: "Error", message: message, preferredStyle: .alert)
                alert.addAction(UIAlertAction(title: "OK", style: .default))
                self?.present(alert, animated: true)
            })
            .disposed(by: disposeBag)

        // Initial state
        transition(to: .enterUsername)
    }
}

// MARK: - UITextFieldDelegate

extension ForgotPasswordViewController: UITextFieldDelegate {
    func textFieldShouldReturn(_ textField: UITextField) -> Bool {
        textField.resignFirstResponder()
        return true
    }
}
