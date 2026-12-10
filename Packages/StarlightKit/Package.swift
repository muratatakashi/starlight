// swift-tools-version: 6.2
import PackageDescription

// アプリ本体（MainActor がデフォルト分離）とそろえる
let mainActorByDefault: [SwiftSetting] = [
    .defaultIsolation(MainActor.self)
]

let package = Package(
    name: "StarlightKit",
    defaultLocalization: "ja",
    platforms: [
        .iOS("27.0")
    ],
    products: [
        .library(name: "Domain", targets: ["Domain"]),
        .library(name: "Data", targets: ["Data"]),
        .library(name: "DesignSystem", targets: ["DesignSystem"]),
        .library(name: "FeaturesMVVM", targets: ["FeaturesMVVM"]),
    ],
    dependencies: [
        .package(url: "https://github.com/onevcat/Kingfisher.git", from: "8.17.0")
    ],
    targets: [
        .target(
            name: "Domain",
            swiftSettings: mainActorByDefault
        ),
        .target(
            name: "Data",
            dependencies: ["Domain"],
            swiftSettings: mainActorByDefault
        ),
        .target(
            name: "DesignSystem",
            dependencies: [
                .product(name: "Kingfisher", package: "Kingfisher")
            ],
            swiftSettings: mainActorByDefault
        ),
        .target(
            name: "FeaturesMVVM",
            dependencies: ["Domain", "DesignSystem"],
            swiftSettings: mainActorByDefault
        ),
        .testTarget(
            name: "DomainTests",
            dependencies: ["Domain"],
            swiftSettings: mainActorByDefault
        ),
        .testTarget(
            name: "DataTests",
            dependencies: ["Data"],
            resources: [.copy("Fixtures")],
            swiftSettings: mainActorByDefault
        ),
        .testTarget(
            name: "FeaturesMVVMTests",
            dependencies: ["FeaturesMVVM"],
            swiftSettings: mainActorByDefault
        ),
    ]
)
