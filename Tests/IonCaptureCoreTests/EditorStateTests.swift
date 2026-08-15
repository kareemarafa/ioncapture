import XCTest
@testable import IonCaptureCore

final class EditorStateTests: XCTestCase {

    private func arrow(
        id: UUID = UUID(),
        from: CGPoint = CGPoint(x: 10, y: 10),
        to: CGPoint = CGPoint(x: 100, y: 100)
    ) -> Annotation {
        Annotation(
            id: id, kind: .arrow, start: from, end: to,
            style: AnnotationStyle(color: .red, lineWidth: 4))
    }

    // MARK: - Immutable ops

    func testAddingAppendsAndKeepsOriginalUntouched() {
        let empty = EditorState()
        let one = empty.adding(arrow())
        XCTAssertEqual(one.annotations.count, 1)
        XCTAssertTrue(empty.annotations.isEmpty)
    }

    func testRemovingById() {
        let a = arrow()
        let b = arrow()
        let state = EditorState().adding(a).adding(b)
        let removed = state.removing(a.id)
        XCTAssertEqual(removed.annotations.map(\.id), [b.id])
    }

    func testUpdatingReplacesInPlaceKeepingOrder() {
        let a = arrow()
        let b = arrow()
        let state = EditorState().adding(a).adding(b)
        var movedA = a
        movedA.start = CGPoint(x: 50, y: 50)
        let updated = state.updating(movedA)
        XCTAssertEqual(updated.annotations.first?.start, CGPoint(x: 50, y: 50))
        XCTAssertEqual(updated.annotations.map(\.id), [a.id, b.id])
    }

    func testMovingOffsetsAllGeometry() {
        var pen = Annotation(
            id: UUID(), kind: .pen, start: .zero, end: .zero,
            style: AnnotationStyle(color: .red, lineWidth: 4))
        pen.points = [CGPoint(x: 1, y: 1), CGPoint(x: 2, y: 2)]
        let moved = pen.moved(by: CGVector(dx: 10, dy: 20))
        XCTAssertEqual(moved.points, [CGPoint(x: 11, y: 21), CGPoint(x: 12, y: 22)])
        XCTAssertEqual(moved.start, CGPoint(x: 10, y: 20))
    }

    // MARK: - Counter numbering

    func testCounterNumbersAssignSequentially() {
        let state = EditorState()
        XCTAssertEqual(state.nextCounterNumber, 1)
        var counter = arrow()
        counter.kind = .counter
        let one = state.adding(counter)
        XCTAssertEqual(one.nextCounterNumber, 2)
    }

    func testCounterNumberIgnoresOtherKinds() {
        let state = EditorState().adding(arrow()).adding(arrow())
        XCTAssertEqual(state.nextCounterNumber, 1)
    }

    // MARK: - History (undo/redo)

    func testUndoRedoRoundTrip() {
        var history = EditorHistory(initial: EditorState())
        history.push(history.present.adding(arrow()))
        XCTAssertEqual(history.present.annotations.count, 1)
        XCTAssertTrue(history.canUndo)

        history.undo()
        XCTAssertTrue(history.present.annotations.isEmpty)
        XCTAssertTrue(history.canRedo)

        history.redo()
        XCTAssertEqual(history.present.annotations.count, 1)
    }

    func testNewEditClearsRedoStack() {
        var history = EditorHistory(initial: EditorState())
        history.push(history.present.adding(arrow()))
        history.undo()
        history.push(history.present.adding(arrow()))
        XCTAssertFalse(history.canRedo)
    }

    func testUndoAtBottomIsNoOp() {
        var history = EditorHistory(initial: EditorState())
        history.undo()
        XCTAssertFalse(history.canUndo)
        XCTAssertTrue(history.present.annotations.isEmpty)
    }

    // MARK: - Hit testing

    func testHitTestFindsTopmostAnnotation() {
        let bottom = Annotation(
            id: UUID(), kind: .rectangle,
            start: CGPoint(x: 0, y: 0), end: CGPoint(x: 100, y: 100),
            style: AnnotationStyle(color: .red, lineWidth: 4))
        let top = Annotation(
            id: UUID(), kind: .rectangle,
            start: CGPoint(x: 40, y: 40), end: CGPoint(x: 140, y: 140),
            style: AnnotationStyle(color: .blue, lineWidth: 4))
        let state = EditorState().adding(bottom).adding(top)
        // (100, 40) lies on BOTH borders — topmost must win.
        XCTAssertEqual(
            AnnotationHitTester.hitTest(CGPoint(x: 100, y: 40), in: state)?.id,
            top.id)
        XCTAssertEqual(
            AnnotationHitTester.hitTest(CGPoint(x: 5, y: 50), in: state)?.id,
            bottom.id)
        XCTAssertNil(AnnotationHitTester.hitTest(CGPoint(x: 300, y: 300), in: state))
    }

    func testHitTestLineUsesDistanceToSegment() {
        let line = Annotation(
            id: UUID(), kind: .line,
            start: CGPoint(x: 0, y: 0), end: CGPoint(x: 100, y: 0),
            style: AnnotationStyle(color: .red, lineWidth: 2))
        let state = EditorState().adding(line)
        XCTAssertNotNil(AnnotationHitTester.hitTest(CGPoint(x: 50, y: 4), in: state))
        XCTAssertNil(AnnotationHitTester.hitTest(CGPoint(x: 50, y: 30), in: state))
    }

    func testHitTestRectangleHitsBorderNotHollowCenter() {
        let rect = Annotation(
            id: UUID(), kind: .rectangle,
            start: CGPoint(x: 0, y: 0), end: CGPoint(x: 200, y: 200),
            style: AnnotationStyle(color: .red, lineWidth: 4))
        let state = EditorState().adding(rect)
        XCTAssertNotNil(AnnotationHitTester.hitTest(CGPoint(x: 100, y: 2), in: state))
        XCTAssertNil(AnnotationHitTester.hitTest(CGPoint(x: 100, y: 100), in: state))
    }

    func testHitTestBlurAndTextHitAnywhereInside() {
        var blur = Annotation(
            id: UUID(), kind: .blur,
            start: CGPoint(x: 0, y: 0), end: CGPoint(x: 100, y: 100),
            style: AnnotationStyle(color: .red, lineWidth: 4))
        blur.kind = .blur
        let state = EditorState().adding(blur)
        XCTAssertNotNil(AnnotationHitTester.hitTest(CGPoint(x: 50, y: 50), in: state))
    }
}
