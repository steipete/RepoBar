// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "RepoBar",
    defaultLocalization: "en",
    platforms: [
        .macOS(.v15),
        .iOS(.v26),
    ],
    products: [
        .library(name: "RepoBarCore", targets: ["RepoBarCore"]),
        // Named to avoid colliding with `RepoBar` on case-insensitive filesystems.
        .executable(name: "repobarcli", targets: ["repobarcli"]),
    ],
    dependencies: [
        .package(url: "https://github.com/steipete/Commander", exact: "0.3.1"),
        .package(url: "https://github.com/sparkle-project/Sparkle", from: "2.8.1"),
        .package(url: "https://github.com/apple/swift-log", from: "1.8.0"),
        .package(url: "https://github.com/apollographql/apollo-ios", from: "2.0.3"),
        .package(url: "https://github.com/onevcat/Kingfisher", from: "8.6.0"),
        .package(url: "https://github.com/steipete/Swiftdansi", from: "0.1.1"),
        .package(url: "https://github.com/apple/swift-markdown", from: "0.7.3"),
        .package(url: "https://github.com/groue/GRDB.swift.git", from: "7.10.0"),
    ],
    targets: [
        .target(
            name: "RepoBarCore",
            dependencies: [
                .product(name: "Apollo", package: "apollo-ios"),
                .product(name: "GRDB", package: "GRDB.swift"),
                .product(name: "Logging", package: "swift-log"),
                .product(name: "Markdown", package: "swift-markdown"),
            ],
            swiftSettings: [
                .enableUpcomingFeature("StrictConcurrency"),
            ]),
        .executableTarget(
            name: "RepoBar",
            dependencies: [
                "RepoBarCore",
                .product(name: "Sparkle", package: "Sparkle"),
                .product(name: "Kingfisher", package: "Kingfisher"),
                .product(name: "Logging", package: "swift-log"),
            ],
            exclude: ["Resources/Info.plist"],
            resources: [.process("Resources/Localizations")],
            swiftSettings: [
                .enableUpcomingFeature("StrictConcurrency"),
                .unsafeFlags([
                    "-Xlinker", "-sectcreate", "-Xlinker", "__TEXT", "-Xlinker", "__info_plist",
                    "-Xlinker", "Sources/RepoBar/Resources/Info.plist",
                ]),
                ]),
        .executableTarget(
            name: "repobarcli",
            dependencies: [
                .product(name: "Commander", package: "Commander"),
                .product(name: "Swiftdansi", package: "Swiftdansi"),
                "RepoBarCore",
            ],
            path: "Sources/repobarcli",
            // Native SwiftPM only relinks after metadata changes if the file is a declared input.
            resources: [.embedInCode("../../version.env")],
            swiftSettings: [
                .enableUpcomingFeature("StrictConcurrency"),
            ],
            linkerSettings: [
                // SwiftPM 6.2's universal build backend does not generate embedInCode accessors.
                .unsafeFlags([
                    "-Xlinker", "-sectcreate", "-Xlinker", "__TEXT", "-Xlinker", "__rb_version",
                    "-Xlinker", "version.env",
                ]),
            ]),
        .testTarget(
            name: "RepoBarTests",
            dependencies: ["RepoBar", "RepoBarCore"],
            swiftSettings: [
                .enableUpcomingFeature("StrictConcurrency"),
                .enableExperimentalFeature("SwiftTesting"),
            ]),
        .testTarget(
            name: "repobarcliTests",
            dependencies: ["repobarcli", "RepoBarCore"],
            path: "Tests/repobarcliTests",
            resources: [
                .process("Fixtures"),
            ],
            swiftSettings: [
                .enableUpcomingFeature("StrictConcurrency"),
                .enableExperimentalFeature("SwiftTesting"),
            ]),
    ])
