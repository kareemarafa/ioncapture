import CoreGraphics

/// Pure geometry helpers for drag-selection and capture-rect math.
/// All functions are stateless and unit-tested; no AppKit types allowed here.
public enum SelectionGeometry {

    /// Selections smaller than this (in points) are treated as accidental clicks.
    public static let minimumSelectionSide: CGFloat = 4

    /// Rect spanned by a drag between two points, regardless of drag direction.
    public static func normalizedRect(from start: CGPoint, to end: CGPoint) -> CGRect {
        CGRect(
            x: min(start.x, end.x),
            y: min(start.y, end.y),
            width: abs(end.x - start.x),
            height: abs(end.y - start.y)
        ).standardized
    }

    /// Snaps a point-space rect outward onto the device pixel grid so captures
    /// never lose the edge row/column the user selected (floor origin, ceil far
    /// edge — in pixel space). Pattern from Snapzy's `pixelAlignedRect` (BSD-3).
    public static func pixelAligned(_ rect: CGRect, scale: CGFloat) -> CGRect {
        guard scale > 0 else { return rect }
        let minX = (rect.minX * scale).rounded(.down)
        let minY = (rect.minY * scale).rounded(.down)
        let maxX = (rect.maxX * scale).rounded(.up)
        let maxY = (rect.maxY * scale).rounded(.up)
        return CGRect(
            x: minX / scale,
            y: minY / scale,
            width: (maxX - minX) / scale,
            height: (maxY - minY) / scale)
    }

    /// Converts between Cocoa's bottom-left-origin coordinates and
    /// CoreGraphics' top-left-origin global coordinates (self-inverse).
    /// `referenceHeight` is the height of the primary display in points.
    public static func flippedToTopLeft(_ rect: CGRect, referenceHeight: CGFloat) -> CGRect {
        CGRect(
            x: rect.origin.x,
            y: referenceHeight - rect.maxY,
            width: rect.width,
            height: rect.height)
    }

    /// Intersection of a selection with its display bounds; `.zero` when disjoint.
    public static func clamped(_ rect: CGRect, to bounds: CGRect) -> CGRect {
        let intersection = rect.intersection(bounds)
        return intersection.isNull ? .zero : intersection
    }

    /// Whether a finished drag is large enough to be an intentional selection.
    public static func meetsMinimumSize(_ rect: CGRect) -> Bool {
        rect.width >= minimumSelectionSide && rect.height >= minimumSelectionSide
    }
}
