import XCTest
@testable import IonCaptureCore

/// Regression tests for security-review findings: crafted persisted data
/// must never crash the app (M2, M3), and filename rendering must strip
/// control characters (hardening).
final class SecurityRegressionTests: XCTestCase {

    // M2: negative capacity in a persisted blob used to trap in
    // Array.prefix(negative) on the next capture.
    func testDecodedNegativeCapacityIsClampedAndAddingDoesNotCrash() throws {
        let json = #"{"entries":["file:///tmp/a.png"],"capacity":-1}"#
        let history = try JSONDecoder().decode(
            CaptureHistory.self, from: Data(json.utf8))
        XCTAssertGreaterThanOrEqual(history.capacity, 1)
        let updated = history.adding(URL(fileURLWithPath: "/tmp/b.png"))
        XCTAssertFalse(updated.entries.isEmpty)
    }

    func testDecodedZeroCapacityIsClamped() throws {
        let json = #"{"entries":[],"capacity":0}"#
        let history = try JSONDecoder().decode(
            CaptureHistory.self, from: Data(json.utf8))
        XCTAssertGreaterThanOrEqual(history.capacity, 1)
    }

    // M3: a huge/non-finite persisted rect used to trap in Int(Double)
    // conversion inside the capture engine.
    func testAbsurdlyLargeDecodedSelectionIsInvalid() throws {
        let json = #"{"rect":[[0,0],[1e300,1e300]],"displayID":1}"#
        let selection = try JSONDecoder().decode(
            LastAreaSelection.self, from: Data(json.utf8))
        XCTAssertFalse(selection.isPlausible)
    }

    func testNegativeSizeSelectionIsInvalid() {
        let selection = LastAreaSelection(
            rect: CGRect(x: 0, y: 0, width: -5, height: 10), displayID: 1)
        XCTAssertFalse(selection.isPlausible)
    }

    func testNormalSelectionIsPlausible() {
        let selection = LastAreaSelection(
            rect: CGRect(x: 100, y: 50, width: 800, height: 600), displayID: 1)
        XCTAssertTrue(selection.isPlausible)
    }

    func testInfiniteOriginSelectionIsInvalid() {
        let selection = LastAreaSelection(
            rect: CGRect(
                x: CGFloat.infinity, y: 0, width: 100, height: 100),
            displayID: 1)
        XCTAssertFalse(selection.isPlausible)
    }

    // Hardening: control characters in a filename template must not survive.
    func testControlCharactersStrippedFromRenderedName() {
        let name = FilenameTemplate.render(
            "shot\n\t\rname", date: Date(), timeZone: .current)
        XCTAssertFalse(name.contains("\n"))
        XCTAssertFalse(name.contains("\t"))
        XCTAssertFalse(name.contains("\r"))
        XCTAssertTrue(name.contains("shot"))
        XCTAssertTrue(name.contains("name"))
    }
}
