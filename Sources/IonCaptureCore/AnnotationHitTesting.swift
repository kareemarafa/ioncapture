import CoreGraphics
import Foundation

/// Hit testing for selecting annotations on the canvas, in image points.
public enum AnnotationHitTester {

    public static let tolerance: CGFloat = 6

    /// Topmost (last-drawn) annotation under the point, if any.
    public static func hitTest(
        _ point: CGPoint, in state: EditorState
    ) -> Annotation? {
        state.annotations.reversed().first { hits(point, annotation: $0) }
    }

    public static func hits(_ point: CGPoint, annotation: Annotation) -> Bool {
        let reach = annotation.style.lineWidth / 2 + tolerance
        switch annotation.kind {
        case .arrow where annotation.style.arrowCurved:
            let control = AnnotationGeometry.curvedArrowControlPoint(
                from: annotation.start, to: annotation.end)
            let samples = AnnotationGeometry.quadCurvePoints(
                from: annotation.start, control: control, to: annotation.end)
            for index in 0..<(samples.count - 1)
            where distanceToSegment(point, samples[index], samples[index + 1]) <= reach {
                return true
            }
            return false
        case .line, .arrow:
            return distanceToSegment(point, annotation.start, annotation.end) <= reach
        case .pen, .highlighter:
            let path = annotation.points
            guard path.count > 1 else {
                return path.first.map { distance(point, $0) <= reach } ?? false
            }
            for index in 0..<(path.count - 1)
            where distanceToSegment(point, path[index], path[index + 1]) <= reach {
                return true
            }
            return false
        case .rectangle, .ellipse:
            // Hollow shapes: hit the border ring, not the empty interior.
            let outer = annotation.rect.insetBy(dx: -reach, dy: -reach)
            let inner = annotation.rect.insetBy(dx: reach, dy: reach)
            return outer.contains(point)
                && !(inner.width > 0 && inner.height > 0 && inner.contains(point))
        case .text, .blur, .gaussianBlur, .filledRectangle, .spotlight:
            return annotation.rect.insetBy(dx: -tolerance, dy: -tolerance)
                .contains(point)
        case .counter:
            return distance(point, annotation.start)
                <= annotation.counterRadius + tolerance
        }
    }

    // MARK: - Geometry

    public static func distance(_ a: CGPoint, _ b: CGPoint) -> CGFloat {
        hypot(a.x - b.x, a.y - b.y)
    }

    public static func distanceToSegment(
        _ point: CGPoint, _ a: CGPoint, _ b: CGPoint
    ) -> CGFloat {
        let abX = b.x - a.x
        let abY = b.y - a.y
        let lengthSquared = abX * abX + abY * abY
        guard lengthSquared > 0 else { return distance(point, a) }
        let t = max(
            0,
            min(1, ((point.x - a.x) * abX + (point.y - a.y) * abY) / lengthSquared))
        let projection = CGPoint(x: a.x + t * abX, y: a.y + t * abY)
        return distance(point, projection)
    }
}
