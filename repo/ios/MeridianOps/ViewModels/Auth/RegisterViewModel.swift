import Foundation
import RxSwift
import RxCocoa

class RegisterViewModel {

    // MARK: - Inputs
    let username = BehaviorRelay<String>(value: "")
    let password = BehaviorRelay<String>(value: "")
    let confirmPassword = BehaviorRelay<String>(value: "")
    let selectedRole = BehaviorRelay<UserRole?>(value: nil)
    /// Three security question/answer pairs indexed 0–2
    let securityQuestions = BehaviorRelay<[SecurityQuestionAnswer]>(value: [
        SecurityQuestionAnswer(questionId: "", answer: ""),
        SecurityQuestionAnswer(questionId: "", answer: ""),
        SecurityQuestionAnswer(questionId: "", answer: "")
    ])
    let organizationalUnit = BehaviorRelay<String>(value: "")
    let registerTapped = PublishSubject<Void>()

    // MARK: - Outputs
    let isLoading: Driver<Bool>
    let registerSuccess: Observable<Void>
    let registerError: Observable<String>
    let canRegister: Driver<Bool>
    let passwordValidationErrors: Driver<[PasswordRule]>

    // MARK: - Private
    private let disposeBag = DisposeBag()
    private let authService = AuthService.shared

    private let isLoadingRelay = BehaviorRelay<Bool>(value: false)
    private let registerSuccessSubject = PublishSubject<Void>()
    private let registerErrorSubject = PublishSubject<String>()

    init() {
        isLoading = isLoadingRelay.asDriver()
        registerSuccess = registerSuccessSubject.asObservable()
        registerError = registerErrorSubject.asObservable()

        let passwordRulesStream = password.map { RegisterViewModel.evaluatePasswordRules($0) }
        passwordValidationErrors = passwordRulesStream.asDriver(onErrorJustReturn: PasswordRule.allRules)

        let allFieldsFilled = Observable.combineLatest(
            username,
            password,
            confirmPassword,
            selectedRole,
            securityQuestions,
            organizationalUnit
        ) { user, pass, confirm, role, questions, ou -> Bool in
            let userOk = !user.trimmingCharacters(in: .whitespaces).isEmpty
            let passOk = !pass.isEmpty
            let confirmOk = !confirm.isEmpty
            let roleOk = role != nil
            let ouOk = !ou.trimmingCharacters(in: .whitespaces).isEmpty
            let questionsOk = questions.count == 3 &&
                questions.allSatisfy {
                    !$0.questionId.isEmpty && !$0.answer.trimmingCharacters(in: .whitespaces).isEmpty
                }
            return userOk && passOk && confirmOk && roleOk && ouOk && questionsOk
        }

        let passwordsMatch = Observable.combineLatest(password, confirmPassword) { $0 == $1 }

        let complexityMet = passwordRulesStream.map { $0.isEmpty }

        canRegister = Observable.combineLatest(allFieldsFilled, passwordsMatch, complexityMet) {
            $0 && $1 && $2
        }
        .distinctUntilChanged()
        .asDriver(onErrorJustReturn: false)

        bindRegisterTapped()
    }

    // MARK: - Password Rule Evaluation

    static func evaluatePasswordRules(_ password: String) -> [PasswordRule] {
        var failed: [PasswordRule] = []
        for rule in PasswordRule.allRules {
            if !rule.isSatisfied(password) {
                failed.append(rule)
            }
        }
        return failed
    }

    // MARK: - Private Binding

    private func bindRegisterTapped() {
        registerTapped
            .filter { [weak self] _ in self?.isLoadingRelay.value == false }
            .withLatestFrom(
                Observable.combineLatest(
                    username,
                    password,
                    confirmPassword,
                    selectedRole,
                    securityQuestions,
                    organizationalUnit
                )
            )
            .do(onNext: { [weak self] _ in self?.isLoadingRelay.accept(true) })
            .flatMapLatest { [weak self] (user, pass, confirm, role, questions, ou) -> Observable<Result<Void, AuthError>> in
                guard let self = self else { return .empty() }

                // Validate locally before network call
                guard pass == confirm else {
                    return Observable.just(.failure(.passwordMismatch))
                }
                let unmet = RegisterViewModel.evaluatePasswordRules(pass)
                guard unmet.isEmpty else {
                    return Observable.just(.failure(.weakPassword))
                }
                guard let userRole = role else {
                    return Observable.just(.failure(.missingRole))
                }

                let request = RegisterRequest(
                    username: user,
                    password: pass,
                    role: userRole,
                    securityQuestions: questions,
                    organizationalUnit: ou
                )
                return self.authService.register(request: request)
                    .map { _ in Result<Void, AuthError>.success(()) }
                    .catch { error in
                        let authError = error as? AuthError ?? AuthError.unknown(error.localizedDescription)
                        return Observable.just(.failure(authError))
                    }
            }
            .observe(on: MainScheduler.instance)
            .subscribe(onNext: { [weak self] result in
                guard let self = self else { return }
                self.isLoadingRelay.accept(false)
                switch result {
                case .success:
                    self.registerSuccessSubject.onNext(())
                case .failure(let error):
                    self.registerErrorSubject.onNext(error.userFacingMessage)
                }
            })
            .disposed(by: disposeBag)
    }
}
