import CoreGraphics
import Foundation

/// Optional CleanShot-style framing applied at export: padding filled with a
/// color or gradient, drop shadow under the content, aspect-ratio presets.
public struct EditorBackground: Equatable, Sendable {
    public enum Fill: Equatable, Sendable {
        case color(AnnotationColor)
        case gradient(top: AnnotationColor, bottom: AnnotationColor)
    }

    /// nil = background disabled.
    public var fill: Fill?
    public var padding: CGFloat
    public var shadow: Bool
    /// Target width/height ratio; canvas grows (never crops) to reach it.
    public var aspect: CGFloat?

    public init(fill: Fill?, padding: CGFloat, shadow: Bool, aspect: CGFloat?) {
        self.fill = fill
        self.padding = padding
        self.shadow = shadow
        self.aspect = aspect
    }

    public static let none = EditorBackground(
        fill: nil, padding: 0, shadow: false, aspect: nil)

    public var isEnabled: Bool { fill != nil }

    /// Final canvas size: content + padding, grown to the aspect preset.
    public func framedCanvasSize(for content: CGSize) -> CGSize {
        guard isEnabled else { return content }
        var size = CGSize(
            width: content.width + padding * 2,
            height: content.height + padding * 2)
        if let aspect, aspect > 0 {
            if size.width / size.height > aspect {
                size.height = size.width / aspect
            } else {
                size.width = size.height * aspect
            }
        }
        return size
    }
}

/// Complete editor document: annotations, optional crop and background frame,
/// all in image-point coordinates. Immutable — operations return new states.
public struct EditorState: Equatable, Sendable {
    public private(set) var annotations: [Annotation]
    public var cropRect: CGRect?
    public var background: EditorBackground

    public init(
        annotations: [Annotation] = [],
        cropRect: CGRect? = nil,
        background: EditorBackground = .none
    ) {
        self.annotations = annotations
        self.cropRect = cropRect
        self.background = background
    }

    public func adding(_ annotation: Annotation) -> EditorState {
        EditorState(
            annotations: annotations + [annotation],
            cropRect: cropRect, background: background)
    }

    public func removing(_ id: UUID) -> EditorState {
        EditorState(
            annotations: annotations.filter { $0.id != id },
            cropRect: cropRect, background: background)
    }

    /// Replaces the annotation with the same id, preserving z-order.
    public func updating(_ annotation: Annotation) -> EditorState {
        EditorState(
            annotations: annotations.map { $0.id == annotation.id ? annotation : $0 },
            cropRect: cropRect, background: background)
    }

    public func withCrop(_ rect: CGRect?) -> EditorState {
        EditorState(annotations: annotations, cropRect: rect, background: background)
    }

    public func withBackground(_ background: EditorBackground) -> EditorState {
        EditorState(annotations: annotations, cropRect: cropRect, background: background)
    }

    public func annotation(with id: UUID) -> Annotation? {
        annotations.first { $0.id == id }
    }

    /// Next badge number for a new `.counter` annotation.
    public var nextCounterNumber: Int {
        annotations.filter { $0.kind == .counter }.count + 1
    }
}

/// Snapshot-based undo/redo. New edits clear the redo stack.
public struct EditorHistory: Sendable {
    private var past: [EditorState] = []
    public private(set) var present: EditorState
    private var future: [EditorState] = []

    public init(initial: EditorState) {
        self.present = initial
    }

    public var canUndo: Bool { !past.isEmpty }
    public var canRedo: Bool { !future.isEmpty }

    public mutating func push(_ state: EditorState) {
        guard state != present else { return }
        past.append(present)
        present = state
        future.removeAll()
    }

    public mutating func undo() {
        guard let previous = past.popLast() else { return }
        future.append(present)
        present = previous
    }

    public mutating func redo() {
        guard let next = future.popLast() else { return }
        past.append(present)
        present = next
    }
}
