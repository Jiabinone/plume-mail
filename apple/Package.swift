// swift-tools-version: 6.0
// SPDX-License-Identifier: MIT
import PackageDescription

let package = Package(
    name: "PlumeApple",
    defaultLocalization: "en",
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
            path: "Sources/PlumeModels",
            resources: [
                .process("Resources")
            ]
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
            name: "PlumeModelsTests",
            dependencies: ["PlumeModels", "PlumeClient"],
            path: "Tests/PlumeModelsTests"
        ),
        .testTarget(
            name: "PlumeAppTests",
            dependencies: ["PlumeModels", "PlumeClient", "PlumeApp"],
            path: "Tests/PlumeAppTests"
        ),
    ]
)
