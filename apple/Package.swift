// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "PlumeApple",
    platforms: [
        .macOS(.v15)
    ],
    products: [
        .library(name: "PlumeModels", targets: ["PlumeModels"]),
        .library(name: "PlumeClient", targets: ["PlumeClient"]),
        .executable(name: "PlumeApp", targets: ["PlumeApp"]),
    ],
    targets: [
        .target(
            name: "PlumeModels",
            path: "Sources/PlumeModels"
        ),
        .target(
            name: "PlumeClient",
            dependencies: ["PlumeModels"],
            path: "Sources/PlumeClient"
        ),
        .executableTarget(
            name: "PlumeApp",
            dependencies: ["PlumeModels", "PlumeClient"],
            path: "Sources/PlumeApp"
        ),
        .testTarget(
            name: "PlumeAppTests",
            dependencies: ["PlumeModels", "PlumeClient"],
            path: "Tests/PlumeAppTests"
        ),
    ]
)
