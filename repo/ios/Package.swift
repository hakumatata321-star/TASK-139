// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "MeridianOps",
    platforms: [.iOS(.v16)],
    dependencies: [
        .package(url: "https://github.com/realm/realm-swift.git", from: "10.46.0"),
        .package(url: "https://github.com/ReactiveX/RxSwift.git", from: "6.6.0"),
    ],
    targets: [
        .target(
            name: "MeridianOps",
            dependencies: [
                .product(name: "RealmSwift", package: "realm-swift"),
                .product(name: "RxSwift", package: "RxSwift"),
                .product(name: "RxCocoa", package: "RxSwift"),
            ]
        ),
        .testTarget(
            name: "MeridianOpsTests",
            dependencies: ["MeridianOps"]
        ),
    ]
)
