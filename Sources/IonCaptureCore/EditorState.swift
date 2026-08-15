import CoreGraphics
import Foundation

/// Complete editor document: annotations plus an optional crop, all in
/// image-point coordinates. Immutable — operations return new states.
public struct EditorState: Equatable, Sendable {
    public private(set) var annotations: [Annotation]
    public var cropRect: CGRect?

    public init(annotations: [Annotation] = [], cropRect: CGRect? = nil) {
        self.annotations = annotations
        self.cropRect = cropRect
    }

    public func adding(_ annotation: Annotation) -> EditorState {
        EditorState(annotations: annotations + [annotation], cropRect: cropRect)
    }

    public func removing(_ id: UUID) -> EditorState {
        EditorState(
            annotations: annotations.filter { $0.id != id }, cropRect: cropRect)
    }

    /// Replaces the annotation with the same id, preserving z-order.
    public func updating(_ annotation: Annotation) -> EditorState {
        EditorState(
            annotations: annotations.map { $0.id == annotation.id ? annotation : $0 },
            cropRect: cropRect)
    }

    public func withCrop(_ rect: CGRect?) -> EditorState {
        EditorState(annotations: annotations, cropRect: rect)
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
