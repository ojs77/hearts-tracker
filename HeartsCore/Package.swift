// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "HeartsCore",
    products: [.library(name: "HeartsCore", targets: ["HeartsCore"])],
    targets: [
        .target(name: "HeartsCore"),
        .testTarget(name: "HeartsCoreTests", dependencies: ["HeartsCore"]),
    ]
)
