import IonCaptureCore

/// What the next canvas click does. `select` manipulates existing
/// annotations; `draw` creates one of the Core annotation kinds; `crop`
/// adjusts the document crop.
enum EditorTool: Equatable {
    case select
    case draw(AnnotationKind)
    case crop

    var drawnKind: AnnotationKind? {
        if case .draw(let kind) = self { return kind }
        return nil
    }
}
