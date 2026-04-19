import UIKit
import RxSwift

class AuthCoordinator {

    // MARK: - Properties
    weak var parentCoordinator: AppCoordinator?
    let navigationController: UINavigationController
    private let disposeBag = DisposeBag()

    // MARK: - Init

    init(navigationController: UINavigationController) {
        self.navigationController = navigationController
    }

    // MARK: - Start

    func start() {
        let viewModel = LoginViewModel()
        let loginVC = LoginViewController(viewModel: viewModel)

        // Wire navigation outputs
        viewModel.loginSuccess
            .observe(on: MainScheduler.instance)
            .subscribe(onNext: { [weak self] _ in
                self?.didLogin()
            })
            .disposed(by: disposeBag)

        viewModel.forgotPasswordTapped
            .observe(on: MainScheduler.instance)
            .subscribe(onNext: { [weak self] in
                self?.showForgotPassword()
            })
            .disposed(by: disposeBag)

        navigationController.setViewControllers([loginVC], animated: false)
    }

    // MARK: - Navigation

    func showRegister() {
        let viewModel = RegisterViewModel()
        let registerVC = RegisterViewController(viewModel: viewModel)

        viewModel.registerSuccess
            .observe(on: MainScheduler.instance)
            .subscribe(onNext: { [weak self] in
                // After registration, return to login
                self?.navigationController.popViewController(animated: true)
            })
            .disposed(by: disposeBag)

        navigationController.pushViewController(registerVC, animated: true)
    }

    func showForgotPassword() {
        let viewModel = ForgotPasswordViewModel()
        let forgotVC = ForgotPasswordViewController(viewModel: viewModel)

        viewModel.resetSuccess
            .observe(on: MainScheduler.instance)
            .subscribe(onNext: { [weak self] in
                // Return to login after successful reset
                self?.navigationController.popViewController(animated: true)
            })
            .disposed(by: disposeBag)

        navigationController.pushViewController(forgotVC, animated: true)
    }

    func didLogin() {
        parentCoordinator?.showMainApp()
    }
}
