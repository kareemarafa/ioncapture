import CoreGraphics
import Foundation

/// Pure geometry for annotation shapes beyond simple rects: curved arrows,
/// aspect-locked drags and edge snapping.
public enum AnnotationGeometry {

    /// Control point for a curved arrow: perpendicular bulge at the chord's
    /// midpoint, proportional to its length.
    public static func curvedArrowControlPoint(
        from start: CGPoint, to end: CGPoint
    ) -> CGPoint {
        let dx = end.x - start.x
        let dy = end.y - start.y
        return CGPoint(
            x: (start.x + end.x) / 2 + dy * 0.25,
            y: (start.y + end.y) / 2 - dx * 0.25)
    }

    /// Sampled points along a quadratic bezier (for hit testing and drawing).
    public static func quadCurvePoints(
        from start: CGPoint,
        control: CGPoint,
        to end: CGPoint,
        samples: Int = 16
    ) -> [CGPoint] {
        (0...samples).map { step in
            let t = CGFloat(step) / CGFloat(samples)
            let inverse = 1 - t
            return CGPoint(
                x: inverse * inverse * start.x + 2 * inverse * t * control.x
                    + t * t * end.x,
                y: inverse * inverse * start.y + 2 * inverse * t * control.y
                    + t * t * end.y)
        }
    }

    /// Rect from an anchored drag constrained to `aspect` (width / height),
    /// growing toward the dragged point regardless of drag direction.
    public static func aspectConstrainedRect(
        from anchor: CGPoint, to point: CGPoint, aspect: CGFloat
    ) -> CGRect {
        guard aspect > 0 else {
            return SelectionGeometry.normalizedRect(from: anchor, to: point)
        }
        let dx = point.x - anchor.x
        let dy = point.y - anchor.y
        var width = abs(dx)
        var height = abs(dy)
        if width / max(height, 0.0001) > aspect {
            height = width / aspect
        } else {
            width = height * aspect
        }
        return CGRect(
            x: dx >= 0 ? anchor.x : anchor.x - width,
            y: dy >= 0 ? anchor.y : anchor.y - height,
            width: width,
            height: height)
    }

    /// Snaps each rect edge independently to the bounds edge when within
    /// `threshold`; edges further away are untouched.
    public static func snappedToEdges(
        _ rect: CGRect, in bounds: CGRect, threshold: CGFloat
    ) -> CGRect {
        var minX = rect.minX
        var minY = rect.minY
        var maxX = rect.maxX
        var maxY = rect.maxY
        if abs(minX - bounds.minX) <= threshold { minX = bounds.minX }
        if abs(minY - bounds.minY) <= threshold { minY = bounds.minY }
        if abs(maxX - bounds.maxX) <= threshold { maxX = bounds.maxX }
        if abs(maxY - bounds.maxY) <= threshold { maxY = bounds.maxY }
        return CGRect(x: minX, y: minY, width: maxX - minX, height: maxY - minY)
    }
}
