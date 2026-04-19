import Foundation
import RxSwift
import RxCocoa

class ForgotPasswordViewModel {

    // MARK: - Inputs
    let username = BehaviorRelay<String>(value: "")
    let questionAnswers = BehaviorRelay<[(questionId: String, answer: String)]>(value: [])
    let newPassword = BehaviorRelay<String>(value: "")
    let submitTapped = PublishSubject<Void>()

    // MARK: - Outputs
    let isLoading: Driver<Bool>
    let securityQuestions: Observable<[SecurityQuestion]>
    let resetSuccess: Observable<Void>
    let resetError: Observable<String>
    let currentStep: Driver<ForgotPasswordStep>

    // MARK: - Private
    private let disposeBag = DisposeBag()
    private let authService = AuthService.shared

    private let isLoadingRelay = BehaviorRelay<Bool>(value: false)
    private let securityQuestionsSubject = PublishSubject<[SecurityQuestion]>()
    private let resetSuccessSubject = PublishSubject<Void>()
    private let resetErrorSubject = PublishSubject<String>()
    private let currentStepRelay = BehaviorRelay<ForgotPasswordStep>(value: .enterUsername)
    private var answersValidated = false

    enum ForgotPasswordStep {
        case enterUsername
        case answerQuestions
        case resetPassword
    }

    init() {
        isLoading = isLoadingRelay.asDriver()
        securityQuestions = securityQuestionsSubject.asObservable()
        resetSuccess = resetSuccessSubject.asObservable()
        resetError = resetErrorSubject.asObservable()
        currentStep = currentStepRelay.asDriver()

        bindSubmitTapped()
    }

    // MARK: - Private Binding

    private func bindSubmitTapped() {
        submitTapped
            .filter { [weak self] in self?.isLoadingRelay.value == false }
            .withLatestFrom(currentStepRelay)
            .subscribe(onNext: { [weak self] step in
                guard let self = self else { return }
                switch step {
                case .enterUsername:   self.fetchSecurityQuestions()
                case .answerQuestions: self.validateAnswers()
                case .resetPassword:   self.resetPassword()
                }
            })
            .disposed(by: disposeBag)
    }

    // MARK: - Step 1

    private func fetchSecurityQuestions() {
        let user = username.value.trimmingCharacters(in: .whitespaces)
        guard !user.isEmpty else {
            resetErrorSubject.onNext("Please enter your username.")
            return
        }
        isLoadingRelay.accept(true)
        do {
            let questions = try authService.getSecurityQuestions(for: user)
            isLoadingRelay.accept(false)
            if questions.isEmpty {
                resetErrorSubject.onNext("No security questions found for this account.")
            } else {
                securityQuestionsSubject.onNext(questions)
                let empty = questions.map { (questionId: String($0.questionId), answer: "") }
                questionAnswers.accept(empty)
                currentStepRelay.accept(.answerQuestions)
            }
        } catch {
            isLoadingRelay.accept(false)
            let msg = (error as? AuthError)?.userFacingMessage ?? error.localizedDescription
            resetErrorSubject.onNext(msg)
        }
    }

    // MARK: - Step 2

    private func validateAnswers() {
        let answers = questionAnswers.value
        guard answers.allSatisfy({ !$0.answer.trimmingCharacters(in: .whitespaces).isEmpty }) else {
            resetErrorSubject.onNext("Please answer all security questions.")
            return
        }
        isLoadingRelay.accept(true)
        let user = username.value
        let tuples = answers.compactMap { pair -> (questionId: Int, answer: String)? in
            guard let qid = Int(pair.questionId) else { return nil }
            return (questionId: qid, answer: pair.answer)
        }
        do {
            _ = try authService.validateSecurityAnswers(username: user, answers: tuples)
            isLoadingRelay.accept(false)
            answersValidated = true
            currentStepRelay.accept(.resetPassword)
        } catch {
            isLoadingRelay.accept(false)
            let msg = (error as? AuthError)?.userFacingMessage ?? "Incorrect answers. Please try again."
            resetErrorSubject.onNext(msg)
        }
    }

    // MARK: - Step 3

    private func resetPassword() {
        let pass = newPassword.value
        guard !pass.isEmpty else {
            resetErrorSubject.onNext("Please enter a new password.")
            return
        }
        let unmet = PasswordRule.allRules.filter { !$0.isSatisfied(pass) }
        guard unmet.isEmpty else {
            let ruleNames = unmet.map { $0.description }.joined(separator: ", ")
            resetErrorSubject.onNext("Password does not meet requirements: \(ruleNames)")
            return
        }
        guard answersValidated else {
            resetErrorSubject.onNext("Session expired. Please start over.")
            currentStepRelay.accept(.enterUsername)
            return
        }
        isLoadingRelay.accept(true)
        let user = username.value
        do {
            try authService.resetPassword(username: user, newPassword: pass)
            isLoadingRelay.accept(false)
            answersValidated = false
            resetSuccessSubject.onNext(())
        } catch {
            isLoadingRelay.accept(false)
            let msg = (error as? AuthError)?.userFacingMessage ?? error.localizedDescription
            resetErrorSubject.onNext(msg)
        }
    }
}
