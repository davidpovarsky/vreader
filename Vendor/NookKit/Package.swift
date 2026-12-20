// swift-tools-version: 6.1
import PackageDescription

let package = Package(
    name: "NookKit",
    defaultLocalization: "en",
    platforms: [.iOS("18.0")],
    products: [
        .library(name: "NookKit", targets: ["NookKit"]),
        .library(name: "NookReaderUI", targets: ["NookReaderUI"])
    ],
    dependencies: [
        .package(url: "https://github.com/swiftlang/swift-markdown.git", "0.7.3"..."0.8.0"),
        .package(url: "https://github.com/swiftlang/swift-cmark.git", exact: "0.8.0")
    ],
    targets: [
        .target(name: "NookKit",
            dependencies: [.product(name: "Markdown", package: "swift-markdown")],
            resources: [.process("Localizable.xcstrings"), .copy("Readability.js"), .copy("Legibility.html"), .copy("RecommendationMap/Models.json")],
            linkerSettings: [.linkedLibrary("sqlite3")]),
        .target(name: "NookReaderUI", dependencies: ["NookKit"],
            resources: [.process("Localizable.xcstrings"), .process("Assets.xcassets")]),
        .testTarget(name: "NookKitTests", dependencies: ["NookKit"])
    ]
)
