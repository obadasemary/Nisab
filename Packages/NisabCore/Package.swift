// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "NisabCore",
    defaultLocalization: "en",
    platforms: [.iOS(.v26), .macOS(.v15)],
    products: [
        .library(name: "NisabCore", type: .dynamic, targets: ["NisabCore"]),
    ],
    targets: [
        .target(name: "NisabCore", resources: [.process("Localizable.xcstrings"), .process("PrivacyInfo.xcprivacy")]),
        .testTarget(
            name: "NisabCoreTests",
            dependencies: ["NisabCore"],
            resources: [.copy("Fixtures")]
        ),
    ],
    swiftLanguageModes: [.v6]
)
