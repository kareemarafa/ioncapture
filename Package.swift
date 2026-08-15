// swift-tools-version:6.0
import PackageDescription

let package = Package(
    name: "IonCapture",
    platforms: [.macOS(.v14)],
    dependencies: [
        .package(url: "https://github.com/sindresorhus/KeyboardShortcuts", from: "2.0.0")
    ],
    targets: [
        .target(name: "IonCaptureCore"),
        .executableTarget(
            name: "IonCapture",
            dependencies: [
                "IonCaptureCore",
                .product(name: "KeyboardShortcuts", package: "KeyboardShortcuts"),
            ]
        ),
        .testTarget(
            name: "IonCaptureCoreTests",
            dependencies: ["IonCaptureCore"]
        ),
    ]
)
