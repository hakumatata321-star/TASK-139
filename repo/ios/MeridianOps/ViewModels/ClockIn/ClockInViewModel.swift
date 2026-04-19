import Foundation
import CoreLocation
import RxSwift
import RxCocoa

class ClockInViewModel: NSObject {

    // MARK: - Inputs
    let checkInTapped = PublishSubject<Void>()
    let locationUpdate = PublishSubject<CLLocationCoordinate2D>()

    // MARK: - Outputs
    let isLoading: Driver<Bool>
    let currentLocation: Driver<CLLocationCoordinate2D?>
    let clockInResult: Observable<ClockIn>
    let clockInError: Observable<String>
    let lastClockIn: Driver<ClockIn?>
    let locationAuthorizationStatus: Driver<CLAuthorizationStatus>

    // MARK: - Private
    private let disposeBag = DisposeBag()
    private let clockInRepository = ClockInRepository.shared
    private let authService = AuthService.shared

    private let isLoadingRelay = BehaviorRelay<Bool>(value: false)
    private let clockInResultSubject = PublishSubject<ClockIn>()
    private let clockInErrorSubject = PublishSubject<String>()
    private let currentLocationRelay = BehaviorRelay<CLLocationCoordinate2D?>(value: nil)
    private let lastClockInRelay = BehaviorRelay<ClockIn?>(value: nil)
    private let authStatusRelay = BehaviorRelay<CLAuthorizationStatus>(value: .notDetermined)

    private let locationManager = CLLocationManager()

    override init() {
        isLoading = isLoadingRelay.asDriver()
        currentLocation = currentLocationRelay.asDriver()
        clockInResult = clockInResultSubject.asObservable()
        clockInError = clockInErrorSubject.asObservable()
        lastClockIn = lastClockInRelay.asDriver()
        locationAuthorizationStatus = authStatusRelay.asDriver()

        super.init()

        setupLocationManager()
        bindLocationUpdates()
        bindCheckInTapped()
        loadLastClockIn()
    }

    // MARK: - Location Setup

    private func setupLocationManager() {
        locationManager.delegate = self
        locationManager.desiredAccuracy = kCLLocationAccuracyBest
        locationManager.requestWhenInUseAuthorization()
        locationManager.startUpdatingLocation()
    }

    private func bindLocationUpdates() {
        locationUpdate
            .map { Optional($0) }
            .bind(to: currentLocationRelay)
            .disposed(by: disposeBag)
    }

    // MARK: - Clock-In Binding

    private func bindCheckInTapped() {
        checkInTapped
            .filter { [weak self] in self?.isLoadingRelay.value == false }
            .withLatestFrom(currentLocationRelay)
            .do(onNext: { [weak self] _ in self?.isLoadingRelay.accept(true) })
            .flatMapLatest { [weak self] coordinate -> Observable<Result<ClockIn, Error>> in
                guard let self = self else { return .empty() }
                guard let coord = coordinate else {
                    return Observable.just(.failure(
                        NSError(domain: "ClockIn", code: 1,
                                userInfo: [NSLocalizedDescriptionKey: "Location unavailable."])))
                }
                guard let userId = self.authService.currentUser?.id else {
                    return Observable.just(.failure(
                        NSError(domain: "ClockIn", code: 2,
                                userInfo: [NSLocalizedDescriptionKey: "Not authenticated."])))
                }
                return Observable.create { [weak self] observer in
                    guard let self = self else { observer.onCompleted(); return Disposables.create() }
                    do {
                        let clockIn = try self.clockInRepository.submit(
                            userId: userId,
                            coordinate: coord,
                            deviceIP: nil
                        )
                        observer.onNext(.success(clockIn))
                    } catch {
                        observer.onNext(.failure(error))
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
                case .success(let clockIn):
                    self.lastClockInRelay.accept(clockIn)
                    self.clockInResultSubject.onNext(clockIn)
                case .failure(let err):
                    self.clockInErrorSubject.onNext(err.localizedDescription)
                }
            })
            .disposed(by: disposeBag)
    }

    // MARK: - Load Last Clock-In

    private func loadLastClockIn() {
        guard let userId = authService.currentUser?.id else { return }
        let last = clockInRepository.getHistory(userId: userId, from: nil, to: nil).first
        lastClockInRelay.accept(last)
    }
}

// MARK: - CLLocationManagerDelegate

extension ClockInViewModel: CLLocationManagerDelegate {
    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let latest = locations.last else { return }
        locationUpdate.onNext(latest.coordinate)
    }

    func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        if currentLocationRelay.value == nil {
            clockInErrorSubject.onNext("Location unavailable: \(error.localizedDescription)")
        }
    }

    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        authStatusRelay.accept(manager.authorizationStatus)
        if manager.authorizationStatus == .authorizedWhenInUse ||
           manager.authorizationStatus == .authorizedAlways {
            manager.startUpdatingLocation()
        }
    }
}
