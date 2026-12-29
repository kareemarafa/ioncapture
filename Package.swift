// swift-tools-version:6.0
import PackageDescription

let package = Package(
    name: "IonCapture",
    platforms: [.macOS(.v14)],
    dependencies: [
        .package(url: "https://github.com/sindresorhus/KeyboardShortcuts", from: "2.0.0"),
        .package(url: "https://github.com/sparkle-project/Sparkle", from: "2.11.1"),
    ],
    targets: [
        .target(name: "IonCaptureCore"),
        .executableTarget(
            name: "IonCapture",
            dependencies: [
                "IonCaptureCore",
                .product(name: "KeyboardShortcuts", package: "KeyboardShortcuts"),
                .product(name: "Sparkle", package: "Sparkle"),
            ],
            // Scripts/build-app.sh embeds Sparkle.framework here.
            linkerSettings: [
                .unsafeFlags([
                    "-Xlinker", "-rpath",
                    "-Xlinker", "@executable_path/../Frameworks",
                ])
            ]
        ),
        .testTarget(
            name: "IonCaptureCoreTests",
            dependencies: ["IonCaptureCore"]
        ),
    ]
)
