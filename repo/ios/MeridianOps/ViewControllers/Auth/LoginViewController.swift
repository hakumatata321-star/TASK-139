import UIKit
import RxSwift
import RxCocoa
import LocalAuthentication

final class LoginViewController: UIViewController {

    // MARK: - ViewModel

    private let viewModel: LoginViewModel

    // MARK: - Coordinator Callbacks

    var onLoginSuccess: (() -> Void)?
    var onForgotPassword: (() -> Void)?
    var onRegister: (() -> Void)?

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

    private let logoImageView: UIImageView = {
        let config = UIImage.SymbolConfiguration(pointSize: 52, weight: .regular)
        let iv = UIImageView(image: UIImage(systemName: "building.2.crop.circle.fill",
                                           withConfiguration: config))
        iv.translatesAutoresizingMaskIntoConstraints = false
        iv.tintColor    = UIColor(named: "AccentColor") ?? .systemBlue
        iv.contentMode  = .scaleAspectFit
        iv.accessibilityLabel = "MeridianOps logo"
        return iv
    }()

    private let titleLabel: UILabel = {
        let lbl = UILabel()
        lbl.translatesAutoresizingMaskIntoConstraints = false
        lbl.text                          = "Sign In"
        lbl.font                          = UIFont.systemFont(ofSize: 28, weight: .bold)
        lbl.adjustsFontForContentSizeCategory = true
        lbl.textColor                     = .label
        lbl.textAlignment                 = .center
        lbl.accessibilityTraits           = .header
        return lbl
    }()

    private let usernameField: UITextField = {
        let tf = UITextField()
        tf.translatesAutoresizingMaskIntoConstraints = false
        tf.placeholder              = "Username"
        tf.borderStyle              = .roundedRect
        tf.autocapitalizationType  = .none
        tf.autocorrectionType      = .no
        tf.spellCheckingType       = .no
        tf.returnKeyType           = .next
        tf.textContentType         = .username
        tf.clearButtonMode         = .whileEditing
        tf.font                    = UIFont.preferredFont(forTextStyle: .body)
        tf.adjustsFontForContentSizeCategory = true
        tf.accessibilityLabel      = "Username"
        return tf
    }()

    private let passwordField: UITextField = {
        let tf = UITextField()
        tf.translatesAutoresizingMaskIntoConstraints = false
        tf.placeholder              = "Password"
        tf.borderStyle              = .roundedRect
        tf.isSecureTextEntry        = true
        tf.autocapitalizationType  = .none
        tf.autocorrectionType      = .no
        tf.returnKeyType           = .done
        tf.textContentType         = .password
        tf.font                    = UIFont.preferredFont(forTextStyle: .body)
        tf.adjustsFontForContentSizeCategory = true
        tf.accessibilityLabel      = "Password"
        return tf
    }()

    private let showPasswordButton: UIButton = {
        let btn = UIButton(type: .custom)
        btn.setImage(UIImage(systemName: "eye"), for: .normal)
        btn.setImage(UIImage(systemName: "eye.slash"), for: .selected)
        btn.tintColor = .secondaryLabel
        btn.accessibilityLabel = "Toggle password visibility"
        return btn
    }()

    private let lockoutLabel: UILabel = {
        let lbl = UILabel()
        lbl.translatesAutoresizingMaskIntoConstraints = false
        lbl.font                          = UIFont.preferredFont(forTextStyle: .footnote)
        lbl.adjustsFontForContentSizeCategory = true
        lbl.textColor                     = .systemRed
        lbl.textAlignment                 = .center
        lbl.numberOfLines                 = 0
        lbl.isHidden                      = true
        lbl.accessibilityTraits           = .updatesFrequently
        return lbl
    }()

    private let loginButton: UIButton = {
        var config               = UIButton.Configuration.filled()
        config.title             = "Sign In"
        config.cornerStyle       = .medium
        config.baseBackgroundColor = UIColor(named: "AccentColor") ?? .systemBlue
        let btn = UIButton(configuration: config)
        btn.translatesAutoresizingMaskIntoConstraints = false
        btn.accessibilityLabel = "Sign In"
        return btn
    }()

    private let biometricButton: UIButton = {
        let btn = UIButton(type: .system)
        btn.translatesAutoresizingMaskIntoConstraints = false
        btn.tintColor = UIColor(named: "AccentColor") ?? .systemBlue
        btn.accessibilityLabel = "Sign in with Biometrics"
        return btn
    }()

    private let registerButton: UIButton = {
        let btn = UIButton(type: .system)
        btn.translatesAutoresizingMaskIntoConstraints = false
        btn.setTitle("Create Account", for: .normal)
        btn.titleLabel?.font = UIFont.preferredFont(forTextStyle: .body)
        btn.titleLabel?.adjustsFontForContentSizeCategory = true
        btn.accessibilityLabel = "Create a new account"
        return btn
    }()

    private let forgotPasswordButton: UIButton = {
        let btn = UIButton(type: .system)
        btn.translatesAutoresizingMaskIntoConstraints = false
        btn.setTitle("Forgot Password?", for: .normal)
        btn.titleLabel?.font = UIFont.preferredFont(forTextStyle: .footnote)
        btn.titleLabel?.adjustsFontForContentSizeCategory = true
        btn.accessibilityLabel = "Forgot your password"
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

    private let bottomActionsStack: UIStackView = {
        let sv = UIStackView()
        sv.translatesAutoresizingMaskIntoConstraints = false
        sv.axis         = .vertical
        sv.alignment    = .center
        sv.spacing      = 8
        return sv
    }()

    // MARK: - Init

    init(viewModel: LoginViewModel) {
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
        navigationController?.setNavigationBarHidden(true, animated: false)
        setupUI()
        setupConstraints()
        setupKeyboard()
        bindViewModel()
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        navigationController?.setNavigationBarHidden(true, animated: animated)
    }

    // MARK: - Setup

    private func setupUI() {
        // Password field right view
        let eyeContainer = UIView(frame: CGRect(x: 0, y: 0, width: 40, height: 40))
        showPasswordButton.frame = CGRect(x: 8, y: 8, width: 24, height: 24)
        eyeContainer.addSubview(showPasswordButton)
        passwordField.rightView     = eyeContainer
        passwordField.rightViewMode = .always

        // Biometric icon
        let context  = LAContext()
        let biometricSymbol: String
        if context.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: nil) {
            biometricSymbol = context.biometryType == .faceID ? "faceid" : "touchid"
        } else {
            biometricSymbol = "faceid"
        }
        let symConfig = UIImage.SymbolConfiguration(pointSize: 28, weight: .regular)
        biometricButton.setImage(UIImage(systemName: biometricSymbol, withConfiguration: symConfig),
                                 for: .normal)

        // Fields stack
        [usernameField, passwordField].forEach { field in
            field.heightAnchor.constraint(greaterThanOrEqualToConstant: 44).isActive = true
        }

        formStack.addArrangedSubview(usernameField)
        formStack.addArrangedSubview(passwordField)
        formStack.addArrangedSubview(lockoutLabel)
        formStack.addArrangedSubview(loginButton)

        bottomActionsStack.addArrangedSubview(biometricButton)
        bottomActionsStack.addArrangedSubview(forgotPasswordButton)
        bottomActionsStack.addArrangedSubview(registerButton)

        loginButton.heightAnchor.constraint(greaterThanOrEqualToConstant: 50).isActive = true
        biometricButton.heightAnchor.constraint(greaterThanOrEqualToConstant: 44).isActive = true

        contentView.addSubview(logoImageView)
        contentView.addSubview(titleLabel)
        contentView.addSubview(formStack)
        contentView.addSubview(activityIndicator)
        contentView.addSubview(bottomActionsStack)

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

            logoImageView.topAnchor.constraint(equalTo: contentView.topAnchor, constant: 60),
            logoImageView.centerXAnchor.constraint(equalTo: contentView.centerXAnchor),
            logoImageView.widthAnchor.constraint(equalToConstant: 72),
            logoImageView.heightAnchor.constraint(equalToConstant: 72),

            titleLabel.topAnchor.constraint(equalTo: logoImageView.bottomAnchor, constant: 16),
            titleLabel.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 32),
            titleLabel.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -32),

            formStack.topAnchor.constraint(equalTo: titleLabel.bottomAnchor, constant: 32),
            formStack.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 24),
            formStack.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -24),

            activityIndicator.topAnchor.constraint(equalTo: formStack.bottomAnchor, constant: 12),
            activityIndicator.centerXAnchor.constraint(equalTo: contentView.centerXAnchor),

            bottomActionsStack.topAnchor.constraint(equalTo: activityIndicator.bottomAnchor, constant: 24),
            bottomActionsStack.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 24),
            bottomActionsStack.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -24),
            bottomActionsStack.bottomAnchor.constraint(equalTo: contentView.bottomAnchor, constant: -40)
        ])
    }

    // MARK: - Keyboard

    private func setupKeyboard() {
        let tap = UITapGestureRecognizer(target: view, action: #selector(UIView.endEditing(_:)))
        tap.cancelsTouchesInView = false
        view.addGestureRecognizer(tap)

        usernameField.delegate = self
        passwordField.delegate = self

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

    // MARK: - ViewModel Binding

    private func bindViewModel() {
        // Inputs
        usernameField.rx.text.orEmpty
            .bind(to: viewModel.username)
            .disposed(by: disposeBag)

        passwordField.rx.text.orEmpty
            .bind(to: viewModel.password)
            .disposed(by: disposeBag)

        loginButton.rx.tap
            .bind(to: viewModel.loginTapped)
            .disposed(by: disposeBag)

        biometricButton.rx.tap
            .bind(to: viewModel.biometricTapped)
            .disposed(by: disposeBag)

        forgotPasswordButton.rx.tap
            .bind(to: viewModel.forgotPasswordTapped)
            .disposed(by: disposeBag)

        registerButton.rx.tap
            .subscribe(onNext: { [weak self] in self?.onRegister?() })
            .disposed(by: disposeBag)

        showPasswordButton.rx.tap
            .subscribe(onNext: { [weak self] in
                guard let self = self else { return }
                self.showPasswordButton.isSelected.toggle()
                self.passwordField.isSecureTextEntry = !self.showPasswordButton.isSelected
            })
            .disposed(by: disposeBag)

        // Outputs — loading
        viewModel.isLoading
            .drive(activityIndicator.rx.isAnimating)
            .disposed(by: disposeBag)

        viewModel.isLoading
            .drive(onNext: { [weak self] loading in
                self?.loginButton.isEnabled   = !loading
                self?.biometricButton.isEnabled = !loading
                UIView.animate(withDuration: 0.2) {
                    self?.loginButton.alpha   = loading ? 0.6 : 1.0
                }
            })
            .disposed(by: disposeBag)

        // Outputs — can login
        viewModel.canLogin
            .drive(loginButton.rx.isEnabled)
            .disposed(by: disposeBag)

        viewModel.canLogin
            .drive(onNext: { [weak self] canLogin in
                UIView.animate(withDuration: 0.2) {
                    self?.loginButton.alpha = canLogin ? 1.0 : 0.5
                }
            })
            .disposed(by: disposeBag)

        // Outputs — biometric availability
        biometricButton.isHidden = !viewModel.biometricAvailable

        // Outputs — lockout message
        viewModel.lockoutMessage
            .drive(onNext: { [weak self] message in
                guard let self = self else { return }
                if let msg = message {
                    self.lockoutLabel.text    = msg
                    self.lockoutLabel.isHidden = false
                    self.loginButton.isEnabled = false
                } else {
                    self.lockoutLabel.isHidden = true
                }
            })
            .disposed(by: disposeBag)

        // Outputs — login success
        viewModel.loginSuccess
            .observe(on: MainScheduler.instance)
            .subscribe(onNext: { [weak self] _ in
                self?.onLoginSuccess?()
            })
            .disposed(by: disposeBag)

        // Outputs — login error
        viewModel.loginError
            .observe(on: MainScheduler.instance)
            .subscribe(onNext: { [weak self] message in
                self?.showErrorAlert(message: message)
            })
            .disposed(by: disposeBag)

        // Forgot password tap
        viewModel.forgotPasswordTapped
            .observe(on: MainScheduler.instance)
            .subscribe(onNext: { [weak self] in
                self?.onForgotPassword?()
            })
            .disposed(by: disposeBag)
    }

    // MARK: - Helpers

    private func showErrorAlert(message: String) {
        let alert = UIAlertController(
            title: "Sign In Failed",
            message: message,
            preferredStyle: .alert
        )
        alert.addAction(UIAlertAction(title: "OK", style: .default))
        present(alert, animated: true)
    }
}

// MARK: - UITextFieldDelegate

extension LoginViewController: UITextFieldDelegate {
    func textFieldShouldReturn(_ textField: UITextField) -> Bool {
        if textField == usernameField {
            passwordField.becomeFirstResponder()
        } else {
            textField.resignFirstResponder()
            viewModel.loginTapped.onNext(())
        }
        return true
    }
}
