import XCTest
@testable import IonCaptureCore

final class CaptureHistoryTests: XCTestCase {

    private func url(_ name: String) -> URL {
        URL(fileURLWithPath: "/tmp/captures/\(name).png")
    }

    func testAddingPrependsNewestFirst() {
        let history = CaptureHistory()
            .adding(url("a"))
            .adding(url("b"))
        XCTAssertEqual(history.entries, [url("b"), url("a")])
    }

    func testAddingIsImmutable() {
        let original = CaptureHistory().adding(url("a"))
        _ = original.adding(url("b"))
        XCTAssertEqual(original.entries, [url("a")])
    }

    func testCapacityEvictsOldest() {
        var history = CaptureHistory(capacity: 3)
        for name in ["a", "b", "c", "d"] {
            history = history.adding(url(name))
        }
        XCTAssertEqual(history.entries, [url("d"), url("c"), url("b")])
    }

    func testAddingDuplicateMovesItToFront() {
        let history = CaptureHistory()
            .adding(url("a"))
            .adding(url("b"))
            .adding(url("a"))
        XCTAssertEqual(history.entries, [url("a"), url("b")])
    }

    func testPrunedDropsMissingFiles() {
        let history = CaptureHistory()
            .adding(url("gone"))
            .adding(url("kept"))
        let pruned = history.pruned(fileExists: { $0 == self.url("kept") })
        XCTAssertEqual(pruned.entries, [url("kept")])
    }

    func testCodableRoundTrip() throws {
        let history = CaptureHistory(capacity: 5).adding(url("a")).adding(url("b"))
        let data = try JSONEncoder().encode(history)
        let decoded = try JSONDecoder().decode(CaptureHistory.self, from: data)
        XCTAssertEqual(decoded, history)
    }

    func testLastAreaSelectionRoundTrip() throws {
        let selection = LastAreaSelection(
            rect: CGRect(x: 1, y: 2, width: 300, height: 400), displayID: 42)
        let data = try JSONEncoder().encode(selection)
        let decoded = try JSONDecoder().decode(LastAreaSelection.self, from: data)
        XCTAssertEqual(decoded, selection)
    }
}
