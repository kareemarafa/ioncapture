import XCTest
@testable import IonCaptureCore

final class UpdateTests: XCTestCase {

    private let validKey = Data(repeating: 7, count: 32).base64EncodedString()
    private let feed = "https://example.com/appcast.xml"

    // MARK: - Configuration

    func testCompleteConfigurationIsAccepted() {
        XCTAssertTrue(UpdateConfiguration.isComplete(
            in: ["SUFeedURL": feed, "SUPublicEDKey": validKey]))
    }

    func testUnbundledRunIsNotConfigured() {
        XCTAssertFalse(UpdateConfiguration.isComplete(in: [:]))
    }

    func testMissingOrEmptyFeedIsRejected() {
        XCTAssertFalse(UpdateConfiguration.isComplete(in: ["SUPublicEDKey": validKey]))
        XCTAssertFalse(UpdateConfiguration.isComplete(
            in: ["SUFeedURL": "", "SUPublicEDKey": validKey]))
    }

    func testMissingOrMalformedKeyIsRejected() {
        XCTAssertFalse(UpdateConfiguration.isComplete(in: ["SUFeedURL": feed]))
        let malformed: [Any] = [
            "", "not base64!", 42,
            Data(repeating: 7, count: 31).base64EncodedString(),
        ]
        for key in malformed {
            XCTAssertFalse(
                UpdateConfiguration.isComplete(
                    in: ["SUFeedURL": feed, "SUPublicEDKey": key]),
                "accepted \(key)")
        }
    }

    // MARK: - Menu title

    func testMenuTitleFollowsStatus() {
        XCTAssertEqual(UpdateStatus.idle.menuTitle, "Check for Updates…")
        XCTAssertEqual(
            UpdateStatus.available(version: "0.5.1").menuTitle,
            "Update to IonCapture 0.5.1…")
        XCTAssertEqual(
            UpdateStatus.readyToInstall(version: "0.5.1").menuTitle,
            "Restart to Update to 0.5.1")
    }

    // MARK: - Unsaved work

    func testNothingUnsavedNeedsNoWarning() {
        XCTAssertNil(UnsavedWork(captures: 0, editors: 0).warning)
    }

    func testWarningNamesWhatWouldBeLost() {
        XCTAssertEqual(
            UnsavedWork(captures: 1, editors: 0).warning,
            "You will lose 1 unsaved capture.")
        XCTAssertEqual(
            UnsavedWork(captures: 0, editors: 1).warning,
            "You will lose the changes in 1 open editor.")
        XCTAssertEqual(
            UnsavedWork(captures: 3, editors: 2).warning,
            "You will lose 3 unsaved captures and the changes in 2 open editors.")
    }
}
