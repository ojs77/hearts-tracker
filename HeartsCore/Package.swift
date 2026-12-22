// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "HeartsCore",
    // Without this, Xcode builds for a very old iOS that has no actors. Linux ignores it.
    platforms: [.iOS("26.0"), .macOS(.v13)],
    products: [.library(name: "HeartsCore", targets: ["HeartsCore"])],
    targets: [
        .target(name: "HeartsCore"),
        .testTarget(name: "HeartsCoreTests", dependencies: ["HeartsCore"]),
    ]
)
