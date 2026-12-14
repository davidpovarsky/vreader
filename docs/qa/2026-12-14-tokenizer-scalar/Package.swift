// swift-tools-version: 6.0
import PackageDescription
let package = Package(
    name: "VReaderSearchComponent",
    platforms: [.macOS(.v13)],
    targets: [
        .target(name: "vreader"),
        .testTarget(name: "vreaderTests", dependencies: ["vreader"])
    ]
)
