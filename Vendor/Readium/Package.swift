// swift-tools-version:5.10
//
//  Copyright 2026 Readium Foundation. All rights reserved.
//  Use of this source code is governed by the BSD-style license
//  available in the top-level LICENSE file of the project.
//

import PackageDescription

let package = Package(
    name: "Readium",
    defaultLocalization: "en",
    platforms: [.iOS("15.0")],
    products: [
        .library(name: "ReadiumShared", targets: ["ReadiumShared"]),
        .library(name: "ReadiumStreamer", targets: ["ReadiumStreamer"]),
        .library(name: "ReadiumNavigator", targets: ["ReadiumNavigator"]),
    ],
    dependencies: [
        .package(url: "https://github.com/ra1028/DifferenceKit.git", from: "1.3.0"),
        .package(url: "https://github.com/readium/Fuzi.git", from: "4.0.0"),
        .package(url: "https://github.com/scinfu/SwiftSoup.git", from: "2.13.5"),
    ],
    targets: [
        // SwiftPM otherwise gives this fork and Hanlin's Weichsel package the same identity.
        .target(
            name: "ReadiumZIPFoundation",
            path: "Sources/ZIPFoundation",
            resources: [.copy("Resources/PrivacyInfo.xcprivacy")]
        ),

        .target(
            name: "Minizip",
            path: "Sources/Minizip",
            cSettings: [.define("NOCRYPT"), .define("NOUNCRYPT")],
            linkerSettings: [.linkedLibrary("z")]
        ),

        .target(
            name: "ReadiumShared",
            dependencies: [
                "Minizip",
                "ReadiumInternal",
                "SwiftSoup",
                .product(name: "ReadiumFuzi", package: "Fuzi"),
                "ReadiumZIPFoundation",
            ],
            path: "Sources/Shared",
            resources: [
                .process("Resources"),
            ],
            linkerSettings: [
                .linkedFramework("CoreServices"),
                .linkedFramework("UIKit"),
            ]
        ),

        .target(
            name: "ReadiumStreamer",
            dependencies: [
                "ReadiumShared",
                .product(name: "ReadiumFuzi", package: "Fuzi"),
            ],
            path: "Sources/Streamer",
            resources: [
                .copy("Assets"),
            ]
        ),

        .target(
            name: "ReadiumNavigator",
            dependencies: [
                "ReadiumInternal",
                "ReadiumShared",
                "DifferenceKit",
                "SwiftSoup",
            ],
            path: "Sources/Navigator",
            exclude: [
                "EPUB/Scripts",
            ],
            resources: [
                .copy("EPUB/Assets"),
                .process("Resources"),
            ]
        ),

        .target(
            name: "ReadiumInternal",
            path: "Sources/Internal"
        ),
    ]
)
