import XCTest
@testable import IonCaptureCore

final class EditorP1Tests: XCTestCase {

    private func annotation(_ kind: AnnotationKind) -> Annotation {
        Annotation(
            kind: kind, start: CGPoint(x: 20, y: 20), end: CGPoint(x: 120, y: 80),
            style: AnnotationStyle(color: .red, lineWidth: 4))
    }

    // MARK: - New kinds hit testing

    func testFilledShapesHitAnywhereInside() {
        for kind in [AnnotationKind.filledRectangle, .gaussianBlur, .spotlight] {
            let state = EditorState().adding(annotation(kind))
            XCTAssertNotNil(
                AnnotationHitTester.hitTest(CGPoint(x: 70, y: 50), in: state),
                "\(kind) should hit inside")
        }
    }

    func testCurvedArrowHitFollowsTheCurveNotTheChord() {
        var arrow = Annotation(
            kind: .arrow, start: CGPoint(x: 0, y: 0), end: CGPoint(x: 200, y: 0),
            style: AnnotationStyle(color: .red, lineWidth: 3))
        arrow.style.arrowCurved = true
        let state = EditorState().adding(arrow)

        // The curve bulges perpendicular to the chord; its apex sits well off
        // the straight line between the endpoints.
        let apex = AnnotationGeometry.curvedArrowControlPoint(
            from: arrow.start, to: arrow.end)
        let nearApex = CGPoint(x: 100, y: apex.y / 2)
        XCTAssertNotNil(AnnotationHitTester.hitTest(nearApex, in: state))
    }

    func testStraightArrowDoesNotHitAtCurveApex() {
        let arrow = Annotation(
            kind: .arrow, start: CGPoint(x: 0, y: 0), end: CGPoint(x: 200, y: 0),
            style: AnnotationStyle(color: .red, lineWidth: 3))
        let state = EditorState().adding(arrow)
        XCTAssertNil(AnnotationHitTester.hitTest(CGPoint(x: 100, y: 25), in: state))
    }

    // MARK: - Background frame

    func testBackgroundDisabledByDefault() {
        XCTAssertEqual(EditorState().background, .none)
        XCTAssertEqual(EditorBackground.none.padding, 0)
    }

    func testWithBackgroundIsImmutableAndUndoFriendly() {
        let state = EditorState()
        let background = EditorBackground(
            fill: .color(.white), padding: 30, shadow: true, aspect: nil)
        let updated = state.withBackground(background)
        XCTAssertEqual(updated.background, background)
        XCTAssertEqual(state.background, .none)
    }

    func testFramedCanvasSizeAddsPadding() {
        let background = EditorBackground(
            fill: .color(.white), padding: 30, shadow: false, aspect: nil)
        let size = background.framedCanvasSize(
            for: CGSize(width: 400, height: 200))
        XCTAssertEqual(size, CGSize(width: 460, height: 260))
    }

    func testFramedCanvasSizeGrowsToAspectPreset() {
        // 400x200 content padded to 460x260, forced to 1:1 -> 460x460.
        let background = EditorBackground(
            fill: .color(.white), padding: 30, shadow: false, aspect: 1)
        let size = background.framedCanvasSize(
            for: CGSize(width: 400, height: 200))
        XCTAssertEqual(size, CGSize(width: 460, height: 460))
    }

    func testFramedCanvasSizeWideAspectGrowsWidth() {
        // 200x400 padded -> 260x460; forced to 16:9 -> width grows.
        let background = EditorBackground(
            fill: .color(.white), padding: 30, shadow: false, aspect: 16.0 / 9.0)
        let size = background.framedCanvasSize(
            for: CGSize(width: 200, height: 400))
        XCTAssertEqual(size.height, 460)
        XCTAssertEqual(size.width, 460 * 16 / 9, accuracy: 0.01)
    }

    // MARK: - Crop aspect + snapping helpers

    func testAspectConstrainedRectKeepsAnchorAndRatio() {
        let rect = AnnotationGeometry.aspectConstrainedRect(
            from: CGPoint(x: 10, y: 10), to: CGPoint(x: 110, y: 40), aspect: 1)
        XCTAssertEqual(rect.width, rect.height, accuracy: 0.001)
        XCTAssertEqual(rect.minX, 10)
        XCTAssertEqual(rect.minY, 10)
    }

    func testAspectConstrainedRectBackwardDrag() {
        let rect = AnnotationGeometry.aspectConstrainedRect(
            from: CGPoint(x: 110, y: 110), to: CGPoint(x: 10, y: 90), aspect: 1)
        XCTAssertEqual(rect.width, rect.height, accuracy: 0.001)
        XCTAssertEqual(rect.maxX, 110)
        XCTAssertEqual(rect.maxY, 110)
    }

    func testEdgeSnappingSnapsNearEdgesOnly() {
        let bounds = CGRect(x: 0, y: 0, width: 500, height: 300)
        let near = CGRect(x: 5, y: 6, width: 490, height: 200)
        let snapped = AnnotationGeometry.snappedToEdges(
            near, in: bounds, threshold: 8)
        XCTAssertEqual(snapped.minX, 0)
        XCTAssertEqual(snapped.minY, 0)
        XCTAssertEqual(snapped.maxX, 500)
        XCTAssertEqual(snapped.maxY, 206)  // far from bottom edge: unchanged

        let far = CGRect(x: 50, y: 50, width: 100, height: 100)
        XCTAssertEqual(
            AnnotationGeometry.snappedToEdges(far, in: bounds, threshold: 8), far)
    }
}
