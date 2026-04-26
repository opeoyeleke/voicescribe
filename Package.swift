// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "VoiceScribe",
    platforms: [.macOS(.v13)],
    products: [
        .executable(name: "VoiceScribe", targets: ["VoiceScribe"])
    ],
    dependencies: [
        .package(url: "https://github.com/sindresorhus/KeyboardShortcuts", "1.15.0"..<"1.16.0"),
    ],
    targets: [
        .executableTarget(
            name: "VoiceScribe",
            dependencies: [
                .product(name: "KeyboardShortcuts", package: "KeyboardShortcuts"),
            ],
            path: "Sources/VoiceScribe",
            resources: [
                .process("Resources")
            ]
        )
    ]
)
