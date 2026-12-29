import XCTest
@testable import IonCaptureCore

final class AppVersionTests: XCTestCase {

    func testShowsVersionAndBuild() {
        XCTAssertEqual(
            AppVersion.label(for: [
                "CFBundleShortVersionString": "0.5.0", "CFBundleVersion": "8",
            ]),
            "Version 0.5.0 (8)")
    }

    func testBuildNumberIsOptional() {
        XCTAssertEqual(
            AppVersion.label(for: ["CFBundleShortVersionString": "0.5.0"]),
            "Version 0.5.0")
    }

    func testUnbundledRunHasNoVersion() {
        XCTAssertEqual(AppVersion.label(for: [:]), "Development build")
    }
}
