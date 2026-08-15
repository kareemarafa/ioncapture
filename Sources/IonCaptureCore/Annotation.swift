import CoreGraphics
import Foundation

public enum AnnotationKind: String, Sendable, CaseIterable {
    case arrow
    case line
    case rectangle
    case filledRectangle
    case ellipse
    case pen
    case highlighter
    case text
    case counter
    /// Mosaic pixelation.
    case blur
    /// Smooth gaussian blur.
    case gaussianBlur
    /// Dims everything outside the marked area.
    case spotlight
}

/// Visual treatment of a text annotation.
public enum TextAnnotationStyle: String, Sendable, CaseIterable {
    case plain
    case boxed
    case outlined
}

/// RGBA color in a UI-framework-free representation.
public struct AnnotationColor: Equatable, Sendable {
    public let red: Double
    public let green: Double
    public let blue: Double
    public let alpha: Double

    public init(red: Double, green: Double, blue: Double, alpha: Double = 1) {
        self.red = red
        self.green = green
        self.blue = blue
        self.alpha = alpha
    }

    public static let red = AnnotationColor(red: 0.93, green: 0.20, blue: 0.18)
    public static let orange = AnnotationColor(red: 0.98, green: 0.58, blue: 0.10)
    public static let yellow = AnnotationColor(red: 0.99, green: 0.83, blue: 0.15)
    public static let green = AnnotationColor(red: 0.22, green: 0.72, blue: 0.32)
    public static let blue = AnnotationColor(red: 0.12, green: 0.46, blue: 0.95)
    public static let purple = AnnotationColor(red: 0.55, green: 0.30, blue: 0.90)
    public static let black = AnnotationColor(red: 0.05, green: 0.05, blue: 0.05)
    public static let white = AnnotationColor(red: 1, green: 1, blue: 1)

    public static let palette: [AnnotationColor] = [
        .red, .orange, .yellow, .green, .blue, .purple, .black, .white,
    ]
}

public struct AnnotationStyle: Equatable, Sendable {
    public var color: AnnotationColor
    public var lineWidth: CGFloat
    public var fontSize: CGFloat
    /// Arrows only: curved (quadratic bezier) instead of straight.
    public var arrowCurved: Bool
    /// Text only.
    public var textStyle: TextAnnotationStyle

    public init(
        color: AnnotationColor,
        lineWidth: CGFloat,
        fontSize: CGFloat = 18,
        arrowCurved: Bool = false,
        textStyle: TextAnnotationStyle = .plain
    ) {
        self.color = color
        self.lineWidth = lineWidth
        self.fontSize = fontSize
        self.arrowCurved = arrowCurved
        self.textStyle = textStyle
    }
}

/// One drawn element, in image-point coordinates (top-left origin).
/// Pure value type; every mutation site returns a copy.
public struct Annotation: Equatable, Sendable, Identifiable {
    public let id: UUID
    public var kind: AnnotationKind
    public var start: CGPoint
    public var end: CGPoint
    /// Freehand path for pen/highlighter.
    public var points: [CGPoint]
    public var text: String
    /// 1-based badge number for `.counter`.
    public var number: Int
    public var style: AnnotationStyle

    public init(
        id: UUID = UUID(),
        kind: AnnotationKind,
        start: CGPoint,
        end: CGPoint,
        points: [CGPoint] = [],
        text: String = "",
        number: Int = 0,
        style: AnnotationStyle
    ) {
        self.id = id
        self.kind = kind
        self.start = start
        self.end = end
        self.points = points
        self.text = text
        self.number = number
        self.style = style
    }

    /// Bounding rect spanned by start/end regardless of drag direction.
    public var rect: CGRect {
        SelectionGeometry.normalizedRect(from: start, to: end)
    }

    /// Badge radius for `.counter` (centered on `start`).
    public var counterRadius: CGFloat {
        12 + style.lineWidth * 1.5
    }

    public func moved(by delta: CGVector) -> Annotation {
        var copy = self
        copy.start = CGPoint(x: start.x + delta.dx, y: start.y + delta.dy)
        copy.end = CGPoint(x: end.x + delta.dx, y: end.y + delta.dy)
        copy.points = points.map { CGPoint(x: $0.x + delta.dx, y: $0.y + delta.dy) }
        return copy
    }
}
