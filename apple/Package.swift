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
        .library(name: "PlumeComposeKit", targets: ["PlumeComposeKit"]),
        .library(name: "PlumeAttachmentsKit", targets: ["PlumeAttachmentsKit"]),
        .library(name: "PlumePrivacyKit", targets: ["PlumePrivacyKit"]),
        .library(name: "PlumeReaderKit", targets: ["PlumeReaderKit"]),
        .library(name: "PlumeProductivityKit", targets: ["PlumeProductivityKit"]),
        .library(name: "PlumeTriageKit", targets: ["PlumeTriageKit"]),
        .library(name: "PlumeClient", targets: ["PlumeClient"]),
        .library(name: "PlumeAppCore", targets: ["PlumeAppCore"]),
        .library(name: "PlumeComposeUI", targets: ["PlumeComposeUI"]),
        .library(name: "PlumeAttachmentsUI", targets: ["PlumeAttachmentsUI"]),
        .library(name: "PlumePrivacyUI", targets: ["PlumePrivacyUI"]),
        .library(name: "PlumeReaderUI", targets: ["PlumeReaderUI"]),
        .library(name: "PlumeProductivityUI", targets: ["PlumeProductivityUI"]),
        .library(name: "PlumeTriageUI", targets: ["PlumeTriageUI"]),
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
            name: "PlumeComposeKit",
            dependencies: ["PlumeModels"],
            path: "Sources/PlumeComposeKit"
        ),
        .target(
            name: "PlumeAttachmentsKit",
            dependencies: ["PlumeModels"],
            path: "Sources/PlumeAttachmentsKit"
        ),
        .target(
            name: "PlumePrivacyKit",
            dependencies: ["PlumeModels"],
            path: "Sources/PlumePrivacyKit"
        ),
        .target(
            name: "PlumeReaderKit",
            dependencies: ["PlumeModels"],
            path: "Sources/PlumeReaderKit"
        ),
        .target(
            name: "PlumeProductivityKit",
            dependencies: ["PlumeModels"],
            path: "Sources/PlumeProductivityKit"
        ),
        .target(
            name: "PlumeTriageKit",
            dependencies: ["PlumeModels"],
            path: "Sources/PlumeTriageKit"
        ),
        .target(
            name: "PlumeClient",
            dependencies: ["PlumeModels"],
            path: "Sources/PlumeClient"
        ),
        .target(
            name: "PlumeAppCore",
            dependencies: [
                "PlumeModels",
                "PlumeClient",
                "PlumeComposeKit",
                "PlumeAttachmentsKit",
                "PlumePrivacyKit",
                "PlumeReaderKit",
                "PlumeProductivityKit",
                "PlumeTriageKit",
            ],
            path: "Sources/PlumeAppCore"
        ),
        .target(
            name: "PlumeComposeUI",
            dependencies: ["PlumeModels", "PlumeClient", "PlumeAppCore", "PlumeComposeKit"],
            path: "Sources/PlumeComposeUI"
        ),
        .target(
            name: "PlumeAttachmentsUI",
            dependencies: ["PlumeModels", "PlumeClient", "PlumeAppCore", "PlumeAttachmentsKit"],
            path: "Sources/PlumeAttachmentsUI"
        ),
        .target(
            name: "PlumePrivacyUI",
            dependencies: ["PlumeModels", "PlumeClient", "PlumeAppCore", "PlumePrivacyKit"],
            path: "Sources/PlumePrivacyUI"
        ),
        .target(
            name: "PlumeReaderUI",
            dependencies: ["PlumeModels", "PlumeClient", "PlumeAppCore", "PlumeReaderKit"],
            path: "Sources/PlumeReaderUI"
        ),
        .target(
            name: "PlumeProductivityUI",
            dependencies: ["PlumeModels", "PlumeClient", "PlumeAppCore", "PlumeProductivityKit"],
            path: "Sources/PlumeProductivityUI"
        ),
        .target(
            name: "PlumeTriageUI",
            dependencies: ["PlumeModels", "PlumeClient", "PlumeAppCore", "PlumeTriageKit"],
            path: "Sources/PlumeTriageUI"
        ),
        .executableTarget(
            name: "PlumeApp",
            dependencies: [
                "PlumeModels",
                "PlumeClient",
                "PlumeAppCore",
                "PlumeComposeKit",
                "PlumeAttachmentsKit",
                "PlumePrivacyKit",
                "PlumeReaderKit",
                "PlumeProductivityKit",
                "PlumeTriageKit",
                "PlumeComposeUI",
                "PlumeAttachmentsUI",
                "PlumePrivacyUI",
                "PlumeReaderUI",
                "PlumeProductivityUI",
                "PlumeTriageUI",
            ],
            path: "Sources/PlumeApp"
        ),
        .testTarget(
            name: "PlumeModelsTests",
            dependencies: ["PlumeModels", "PlumeClient"],
            path: "Tests/PlumeModelsTests"
        ),
        .testTarget(
            name: "PlumeComposeKitTests",
            dependencies: ["PlumeModels", "PlumeComposeKit", "PlumeClient"],
            path: "Tests/PlumeComposeKitTests"
        ),
        .testTarget(
            name: "PlumeAttachmentsKitTests",
            dependencies: ["PlumeModels", "PlumeAttachmentsKit"],
            path: "Tests/PlumeAttachmentsKitTests"
        ),
        .testTarget(
            name: "PlumePrivacyKitTests",
            dependencies: ["PlumeModels", "PlumePrivacyKit"],
            path: "Tests/PlumePrivacyKitTests"
        ),
        .testTarget(
            name: "PlumeReaderKitTests",
            dependencies: ["PlumeModels", "PlumeReaderKit"],
            path: "Tests/PlumeReaderKitTests"
        ),
        .testTarget(
            name: "PlumeProductivityKitTests",
            dependencies: ["PlumeModels", "PlumeProductivityKit", "PlumeClient"],
            path: "Tests/PlumeProductivityKitTests"
        ),
        .testTarget(
            name: "PlumeTriageKitTests",
            dependencies: ["PlumeModels", "PlumeTriageKit"],
            path: "Tests/PlumeTriageKitTests"
        ),
        .testTarget(
            name: "PlumeAppTests",
            dependencies: [
                "PlumeModels",
                "PlumeClient",
                "PlumeAppCore",
                "PlumeComposeKit",
                "PlumeAttachmentsKit",
                "PlumePrivacyKit",
                "PlumeReaderKit",
                "PlumeProductivityKit",
                "PlumeTriageKit",
                "PlumeComposeUI",
                "PlumeAttachmentsUI",
                "PlumePrivacyUI",
                "PlumeReaderUI",
                "PlumeProductivityUI",
                "PlumeTriageUI",
                "PlumeApp",
            ],
            path: "Tests/PlumeAppTests"
        ),
    ]
)
