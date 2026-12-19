// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "QuotaBar",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .library(
            name: "QuotaBarCore",
            targets: ["QuotaBarCore"]
        ),
        .executable(
            name: "QuotaBar",
            targets: ["QuotaBar"]
        )
    ],
    targets: [
        .target(
            name: "QuotaBarCore",
            path: "Sources/QuotaBarCore"
        ),
        .executableTarget(
            name: "QuotaBar",
            dependencies: ["QuotaBarCore"],
            path: "Sources/QuotaBar"
        ),
        .testTarget(
            name: "QuotaBarCoreTests",
            dependencies: ["QuotaBarCore"],
            path: "Tests/QuotaBarCoreTests"
        )
    ]
)
