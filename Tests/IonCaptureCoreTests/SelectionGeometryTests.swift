import XCTest
@testable import IonCaptureCore

final class SelectionGeometryTests: XCTestCase {

    // MARK: - normalizedRect

    func testNormalizedRectForwardDrag() {
        let rect = SelectionGeometry.normalizedRect(
            from: CGPoint(x: 10, y: 20), to: CGPoint(x: 110, y: 220))
        XCTAssertEqual(rect, CGRect(x: 10, y: 20, width: 100, height: 200))
    }

    func testNormalizedRectBackwardDrag() {
        let rect = SelectionGeometry.normalizedRect(
            from: CGPoint(x: 110, y: 220), to: CGPoint(x: 10, y: 20))
        XCTAssertEqual(rect, CGRect(x: 10, y: 20, width: 100, height: 200))
    }

    func testNormalizedRectMixedDrag() {
        let rect = SelectionGeometry.normalizedRect(
            from: CGPoint(x: 110, y: 20), to: CGPoint(x: 10, y: 220))
        XCTAssertEqual(rect, CGRect(x: 10, y: 20, width: 100, height: 200))
    }

    func testNormalizedRectZeroSize() {
        let rect = SelectionGeometry.normalizedRect(
            from: CGPoint(x: 5, y: 5), to: CGPoint(x: 5, y: 5))
        XCTAssertEqual(rect, CGRect(x: 5, y: 5, width: 0, height: 0))
    }

    // MARK: - pixelAligned

    func testPixelAlignedAtScale1IsIntegral() {
        let rect = SelectionGeometry.pixelAligned(
            CGRect(x: 10.4, y: 20.6, width: 100.2, height: 50.7), scale: 1)
        XCTAssertEqual(rect, CGRect(x: 10, y: 20, width: 101, height: 52))
    }

    func testPixelAlignedAtScale2SnapsToHalfPoints() {
        // 10.3pt * 2 = 20.6px -> floor 20px -> 10.0pt origin
        // width must cover through (10.3 + 100.2) = 110.5pt = 221px -> ceil stays 221px
        // so aligned width = 221/2 - 10 = 100.5pt
        let rect = SelectionGeometry.pixelAligned(
            CGRect(x: 10.3, y: 20.0, width: 100.2, height: 50.0), scale: 2)
        XCTAssertEqual(rect.origin.x, 10.0, accuracy: 0.0001)
        XCTAssertEqual(rect.width, 100.5, accuracy: 0.0001)
        XCTAssertEqual(rect.origin.y, 20.0, accuracy: 0.0001)
        XCTAssertEqual(rect.height, 50.0, accuracy: 0.0001)
    }

    func testPixelAlignedNeverShrinksBelowSelection() {
        let original = CGRect(x: 3.7, y: 9.1, width: 55.3, height: 41.9)
        let aligned = SelectionGeometry.pixelAligned(original, scale: 2)
        XCTAssertTrue(aligned.contains(original))
    }

    // MARK: - flippedToTopLeft (Cocoa bottom-left -> CG top-left global coords)

    func testFlippedToTopLeft() {
        // Main display 1000pt tall. A rect whose Cocoa origin.y is 100 with
        // height 200 has its top edge at cocoa y=300 -> CG y = 1000 - 300 = 700.
        let flipped = SelectionGeometry.flippedToTopLeft(
            CGRect(x: 50, y: 100, width: 400, height: 200), referenceHeight: 1000)
        XCTAssertEqual(flipped, CGRect(x: 50, y: 700, width: 400, height: 200))
    }

    func testFlipIsItsOwnInverse() {
        let rect = CGRect(x: 12, y: 34, width: 56, height: 78)
        let twice = SelectionGeometry.flippedToTopLeft(
            SelectionGeometry.flippedToTopLeft(rect, referenceHeight: 900),
            referenceHeight: 900)
        XCTAssertEqual(twice, rect)
    }

    // MARK: - clamped

    func testClampedRectInsideBoundsIsUnchanged() {
        let bounds = CGRect(x: 0, y: 0, width: 500, height: 500)
        let rect = CGRect(x: 10, y: 10, width: 100, height: 100)
        XCTAssertEqual(SelectionGeometry.clamped(rect, to: bounds), rect)
    }

    func testClampedRectOverflowingIsIntersected() {
        let bounds = CGRect(x: 0, y: 0, width: 500, height: 500)
        let rect = CGRect(x: 450, y: -20, width: 100, height: 100)
        XCTAssertEqual(
            SelectionGeometry.clamped(rect, to: bounds),
            CGRect(x: 450, y: 0, width: 50, height: 80))
    }

    func testClampedRectFullyOutsideIsZero() {
        let bounds = CGRect(x: 0, y: 0, width: 500, height: 500)
        let rect = CGRect(x: 600, y: 600, width: 100, height: 100)
        XCTAssertEqual(SelectionGeometry.clamped(rect, to: bounds), .zero)
    }

    // MARK: - meetsMinimumSize

    func testTinySelectionRejected() {
        XCTAssertFalse(SelectionGeometry.meetsMinimumSize(
            CGRect(x: 0, y: 0, width: 2, height: 2)))
        XCTAssertTrue(SelectionGeometry.meetsMinimumSize(
            CGRect(x: 0, y: 0, width: 8, height: 8)))
    }
}
