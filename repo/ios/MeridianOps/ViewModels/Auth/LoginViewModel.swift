import Foundation
import RxSwift
import RxCocoa

class LoginViewModel {

    // MARK: - Inputs
    let username = BehaviorRelay<String>(value: "")
    let password = BehaviorRelay<String>(value: "")
    let loginTapped = PublishSubject<Void>()
    let biometricTapped = PublishSubject<Void>()
    let forgotPasswordTapped = PublishSubject<Void>()

    // MARK: - Outputs
    let isLoading: Driver<Bool>
    let loginSuccess: Observable<Session>
    let loginError: Observable<String>
    let canLogin: Driver<Bool>
    let lockoutMessage: Driver<String?>
    let biometricAvailable: Bool

    // MARK: - Private
    private let disposeBag = DisposeBag()
    private let authService = AuthService.shared
    private let biometricService = BiometricService.shared
    private let deviceFingerprintService = DeviceFingerprintService.shared
    private let keychainService = KeychainService.shared

    private let isLoadingRelay = BehaviorRelay<Bool>(value: false)
    private let loginSuccessSubject = PublishSubject<Session>()
    private let loginErrorSubject = PublishSubject<String>()
    private let lockoutMessageRelay = BehaviorRelay<String?>(value: nil)

    init() {
        biometricAvailable = (try? keychainService.getString(.biometricEnrollment)) != nil

        isLoading = isLoadingRelay.asDriver()

        canLogin = Observable.combineLatest(username, password) { user, pass in
            !user.trimmingCharacters(in: .whitespaces).isEmpty && !pass.isEmpty
        }
        .distinctUntilChanged()
        .asDriver(onErrorJustReturn: false)

        loginSuccess = loginSuccessSubject.asObservable()
        loginError = loginErrorSubject.asObservable()
        lockoutMessage = lockoutMessageRelay.asDriver()

        bindLoginTapped()
        bindBiometricTapped()
    }

    // MARK: - Private Binding

    private func bindLoginTapped() {
        loginTapped
            .withLatestFrom(Observable.combineLatest(username, password))
            .filter { [weak self] _ in self?.isLoadingRelay.value == false }
            .do(onNext: { [weak self] _ in self?.isLoadingRelay.accept(true) })
            .flatMapLatest { [weak self] (user, pass) -> Observable<Result<Session, AuthError>> in
                guard let self = self else { return .empty() }
                return Observable.create { observer in
                    do {
                        let fingerprint = self.deviceFingerprintService.currentFingerprint()
                        let session = try self.authService.login(
                            username: user, password: pass, deviceFingerprint: fingerprint)
                        observer.onNext(.success(session))
                    } catch let e as AuthError {
                        observer.onNext(.failure(e))
                    } catch {
                        observer.onNext(.failure(.unknown(error.localizedDescription)))
                    }
                    observer.onCompleted()
                    return Disposables.create()
                }
            }
            .observe(on: MainScheduler.instance)
            .subscribe(onNext: { [weak self] result in
                guard let self = self else { return }
                self.isLoadingRelay.accept(false)
                switch result {
                case .success(let session):
                    self.lockoutMessageRelay.accept(nil)
                    self.loginSuccessSubject.onNext(session)
                case .failure(let error):
                    switch error {
                    case .accountLocked(let remainingSeconds):
                        let minutes = Int(remainingSeconds / 60)
                        let seconds = Int(remainingSeconds) % 60
                        self.lockoutMessageRelay.accept(
                            "Account locked. Try again in \(minutes)m \(seconds)s.")
                    default:
                        self.lockoutMessageRelay.accept(nil)
                        self.loginErrorSubject.onNext(error.userFacingMessage)
                    }
                }
            })
            .disposed(by: disposeBag)
    }

    private func bindBiometricTapped() {
        biometricTapped
            .filter { [weak self] in self?.biometricAvailable == true }
            .filter { [weak self] _ in self?.isLoadingRelay.value == false }
            .do(onNext: { [weak self] in self?.isLoadingRelay.accept(true) })
            .flatMapLatest { [weak self] _ -> Observable<Result<Session, AuthError>> in
                guard let self = self else { return .empty() }
                return Observable.create { [weak self] observer in
                    guard let self = self else {
                        observer.onCompleted()
                        return Disposables.create()
                    }
                    self.biometricService.authenticate(reason: "Log in to MeridianOps") { result in
                        switch result {
                        case .success:
                            do {
                                let fingerprint = self.deviceFingerprintService.currentFingerprint()
                                let session = try self.authService.restoreSessionWithBiometric(
                                    deviceFingerprint: fingerprint
                                )
                                observer.onNext(.success(session))
                            } catch let e as AuthError {
                                observer.onNext(.failure(e))
                            } catch {
                                observer.onNext(.failure(.unknown(error.localizedDescription)))
                            }
                        case .failure(let bioError):
                            observer.onNext(.failure(.unknown(bioError.localizedDescription)))
                        }
                        observer.onCompleted()
                    }
                    return Disposables.create()
                }
            }
            .observe(on: MainScheduler.instance)
            .subscribe(onNext: { [weak self] result in
                guard let self = self else { return }
                self.isLoadingRelay.accept(false)
                switch result {
                case .success(let session):
                    self.loginSuccessSubject.onNext(session)
                case .failure(let error):
                    self.loginErrorSubject.onNext(error.userFacingMessage)
                }
            })
            .disposed(by: disposeBag)
    }
}
