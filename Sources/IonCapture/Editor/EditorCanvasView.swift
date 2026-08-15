import AppKit
import IonCaptureCore

/// AppKit canvas: displays the capture with annotations, and handles all
/// mouse/keyboard interaction. Mid-drag geometry lives here as transient
/// values; only finished gestures are committed to the undo history.
final class EditorCanvasView: NSView, NSTextFieldDelegate {

    private let viewModel: EditorViewModel

    /// Annotation being created by the current drag (not yet in the document).
    private var draft: Annotation?
    /// Replacement for a document annotation while it is being moved/resized.
    private var transient: Annotation?
    private var draftCrop: CGRect?

    private enum DragMode {
        case none
        case create
        case move(original: Annotation, grabPoint: CGPoint)
        case resize(original: Annotation, handle: Handle)
        case crop
    }

    private enum Handle {
        case start
        case end
        case corner(Int)  // 0 TL, 1 TR, 2 BL, 3 BR of the bounding rect
    }

    private var dragMode: DragMode = .none
    private var textField: NSTextField?
    private var editingTextID: UUID?

    init(viewModel: EditorViewModel) {
        self.viewModel = viewModel
        super.init(frame: .zero)
        viewModel.onContentChanged = { [weak self] in self?.needsDisplay = true }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("not used") }

    override var isFlipped: Bool { true }
    override var acceptsFirstResponder: Bool { true }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        window?.makeFirstResponder(self)
    }

    // MARK: - Coordinate mapping (image points <-> view)

    /// Canvas content = image plus the live background frame (when enabled).
    private var framedPointSize: CGSize {
        viewModel.state.background.framedCanvasSize(for: viewModel.imagePointSize)
    }

    /// Image origin inside the framed canvas (content is centered).
    private var contentInset: CGPoint {
        let framed = framedPointSize
        let image = viewModel.imagePointSize
        return CGPoint(
            x: (framed.width - image.width) / 2,
            y: (framed.height - image.height) / 2)
    }

    private var fitScale: CGFloat {
        let size = framedPointSize
        guard size.width > 0, size.height > 0, bounds.width > 0 else { return 1 }
        return min(bounds.width / size.width, bounds.height / size.height)
    }

    private var imageOrigin: CGPoint {
        let size = framedPointSize
        let scale = fitScale
        return CGPoint(
            x: (bounds.width - size.width * scale) / 2,
            y: (bounds.height - size.height * scale) / 2)
    }

    private func toImage(_ viewPoint: CGPoint) -> CGPoint {
        let origin = imageOrigin
        let inset = contentInset
        let scale = fitScale
        let size = viewModel.imagePointSize
        return CGPoint(
            x: min(max((viewPoint.x - origin.x) / scale - inset.x, 0), size.width),
            y: min(max((viewPoint.y - origin.y) / scale - inset.y, 0), size.height))
    }

    private func toView(_ imagePoint: CGPoint) -> CGPoint {
        let origin = imageOrigin
        let inset = contentInset
        let scale = fitScale
        return CGPoint(
            x: origin.x + (imagePoint.x + inset.x) * scale,
            y: origin.y + (imagePoint.y + inset.y) * scale)
    }

    // MARK: - Drawing

    override func draw(_ dirtyRect: NSRect) {
        NSColor.windowBackgroundColor.setFill()
        bounds.fill()

        guard let context = NSGraphicsContext.current?.cgContext else { return }
        let size = viewModel.imagePointSize

        context.saveGState()
        context.translateBy(x: imageOrigin.x, y: imageOrigin.y)
        context.scaleBy(x: fitScale, y: fitScale)

        drawBackgroundFrame(in: context)
        context.translateBy(x: contentInset.x, y: contentInset.y)

        if viewModel.state.background.shadow,
           viewModel.state.background.isEnabled {
            context.saveGState()
            context.setShadow(
                offset: CGSize(width: 0, height: 6), blur: 16,
                color: CGColor(gray: 0, alpha: 0.35))
            NSImage(cgImage: viewModel.baseImage, size: size)
                .draw(in: CGRect(origin: .zero, size: size))
            context.restoreGState()
        } else {
            NSImage(cgImage: viewModel.baseImage, size: size)
                .draw(in: CGRect(origin: .zero, size: size))
        }

        AnnotationRenderer.draw(
            displayedAnnotations(), in: context,
            baseImage: viewModel.baseImage,
            imagePointSize: size, scale: viewModel.scale)

        drawCropOverlay(in: context)
        drawSelectionChrome(in: context)
        context.restoreGState()
    }

    /// Live preview of the export background frame.
    private func drawBackgroundFrame(in context: CGContext) {
        let background = viewModel.state.background
        guard background.isEnabled else { return }
        let full = CGRect(origin: .zero, size: framedPointSize)
        switch background.fill {
        case .color(let color):
            context.setFillColor(AnnotationRenderer.cgColor(color))
            context.fill(full)
        case .gradient(let top, let bottom):
            // View space is flipped: "top" color belongs at minY.
            if let gradient = CGGradient(
                colorsSpace: CGColorSpace(name: CGColorSpace.sRGB),
                colors: [
                    AnnotationRenderer.cgColor(top),
                    AnnotationRenderer.cgColor(bottom),
                ] as CFArray,
                locations: [0, 1]) {
                context.saveGState()
                context.clip(to: full)
                context.drawLinearGradient(
                    gradient,
                    start: CGPoint(x: full.midX, y: 0),
                    end: CGPoint(x: full.midX, y: full.maxY),
                    options: [])
                context.restoreGState()
            }
        case nil:
            break
        }
    }

    private func displayedAnnotations() -> [Annotation] {
        var annotations = viewModel.state.annotations
        if let transient {
            annotations = annotations.map { $0.id == transient.id ? transient : $0 }
        }
        if let draft, editingTextID == nil || draft.kind != .text {
            annotations.append(draft)
        }
        return annotations
    }

    private func drawCropOverlay(in context: CGContext) {
        guard let crop = draftCrop ?? viewModel.state.cropRect else { return }
        let size = viewModel.imagePointSize
        let full = CGRect(origin: .zero, size: size)

        context.saveGState()
        context.setFillColor(CGColor(gray: 0, alpha: 0.5))
        context.addRect(full)
        context.addRect(crop)
        context.fillPath(using: .evenOdd)
        context.setStrokeColor(CGColor(gray: 1, alpha: 0.9))
        context.setLineWidth(1.5 / fitScale)
        context.stroke(crop)
        context.restoreGState()
    }

    private func drawSelectionChrome(in context: CGContext) {
        guard let selected = selectedAnnotation() else { return }
        let onePixel = 1 / fitScale

        context.saveGState()
        context.setStrokeColor(NSColor.controlAccentColor.cgColor)
        context.setLineWidth(onePixel)
        context.setLineDash(phase: 0, lengths: [4 * onePixel, 3 * onePixel])
        context.stroke(chromeRect(for: selected).insetBy(
            dx: -4 * onePixel, dy: -4 * onePixel))
        context.setLineDash(phase: 0, lengths: [])

        for handle in handlePoints(for: selected) {
            let radius = 4 * onePixel
            let rect = CGRect(
                x: handle.x - radius, y: handle.y - radius,
                width: radius * 2, height: radius * 2)
            context.setFillColor(CGColor(gray: 1, alpha: 1))
            context.fillEllipse(in: rect)
            context.setLineWidth(onePixel)
            context.strokeEllipse(in: rect)
        }
        context.restoreGState()
    }

    private func selectedAnnotation() -> Annotation? {
        guard let id = viewModel.selectedID else { return nil }
        if let transient, transient.id == id { return transient }
        return viewModel.state.annotation(with: id)
    }

    private func chromeRect(for annotation: Annotation) -> CGRect {
        switch annotation.kind {
        case .counter:
            let radius = annotation.counterRadius
            return CGRect(
                x: annotation.start.x - radius, y: annotation.start.y - radius,
                width: radius * 2, height: radius * 2)
        case .pen, .highlighter:
            var rect = CGRect.null
            for point in annotation.points {
                rect = rect.union(CGRect(origin: point, size: .zero))
            }
            return rect.isNull ? annotation.rect : rect
        default:
            return annotation.rect
        }
    }

    private func handlePoints(for annotation: Annotation) -> [CGPoint] {
        handles(for: annotation).map(\.1)
    }

    private func handles(for annotation: Annotation) -> [(Handle, CGPoint)] {
        switch annotation.kind {
        case .line, .arrow:
            return [(.start, annotation.start), (.end, annotation.end)]
        case .rectangle, .filledRectangle, .ellipse, .blur, .gaussianBlur,
             .spotlight, .text:
            let rect = annotation.rect
            return [
                (.corner(0), CGPoint(x: rect.minX, y: rect.minY)),
                (.corner(1), CGPoint(x: rect.maxX, y: rect.minY)),
                (.corner(2), CGPoint(x: rect.minX, y: rect.maxY)),
                (.corner(3), CGPoint(x: rect.maxX, y: rect.maxY)),
            ]
        case .pen, .highlighter, .counter:
            return []
        }
    }

    // MARK: - Mouse

    override func mouseDown(with event: NSEvent) {
        commitTextEditingIfNeeded()
        let point = toImage(convert(event.locationInWindow, from: nil))

        switch viewModel.tool {
        case .select:
            beginSelectDrag(at: point, clickCount: event.clickCount)
        case .crop:
            dragMode = .crop
            draftCrop = CGRect(origin: point, size: .zero)
            dragAnchor = point
        case .draw(let kind):
            beginCreate(kind: kind, at: point, clickCount: event.clickCount)
        }
        needsDisplay = true
    }

    private var dragAnchor: CGPoint = .zero

    private func beginSelectDrag(at point: CGPoint, clickCount: Int) {
        if let selected = selectedAnnotation() {
            let grabRadius = 8 / fitScale
            for (handle, position) in handles(for: selected)
            where AnnotationHitTester.distance(point, position) <= grabRadius {
                dragMode = .resize(original: selected, handle: handle)
                return
            }
        }
        if let hit = AnnotationHitTester.hitTest(point, in: viewModel.state) {
            if clickCount == 2, hit.kind == .text {
                viewModel.selectedID = hit.id
                editExistingText(hit)
                dragMode = .none
                return
            }
            viewModel.selectedID = hit.id
            dragMode = .move(original: hit, grabPoint: point)
        } else {
            viewModel.selectedID = nil
            dragMode = .none
        }
    }

    private func beginCreate(kind: AnnotationKind, at point: CGPoint, clickCount: Int) {
        viewModel.selectedID = nil
        var annotation = Annotation(
            kind: kind, start: point, end: point, style: viewModel.currentStyle)

        switch kind {
        case .pen, .highlighter:
            annotation.points = [point]
        case .counter:
            annotation.number = viewModel.state.nextCounterNumber
        case .text:
            beginTextEditing(annotation)
            return
        default:
            break
        }
        draft = annotation
        dragMode = .create
    }

    override func mouseDragged(with event: NSEvent) {
        let point = toImage(convert(event.locationInWindow, from: nil))

        switch dragMode {
        case .create:
            guard var annotation = draft else { return }
            switch annotation.kind {
            case .pen, .highlighter:
                annotation.points.append(point)
            case .counter:
                annotation.start = point
                annotation.end = point
            default:
                annotation.end = point
            }
            draft = annotation
        case .move(let original, let grabPoint):
            transient = original.moved(
                by: CGVector(dx: point.x - grabPoint.x, dy: point.y - grabPoint.y))
        case .resize(let original, let handle):
            transient = resized(original, handle: handle, to: point)
        case .crop:
            let bounds = CGRect(origin: .zero, size: viewModel.imagePointSize)
            if let aspect = viewModel.cropAspect {
                // Bounds-aware so the locked ratio survives near edges;
                // snapping is skipped because it would also break the ratio.
                draftCrop = AnnotationGeometry.aspectFittedRect(
                    from: dragAnchor, to: point, aspect: aspect, bounds: bounds)
            } else {
                let rect = AnnotationGeometry.snappedToEdges(
                    SelectionGeometry.normalizedRect(from: dragAnchor, to: point),
                    in: bounds, threshold: 8 / fitScale)
                draftCrop = SelectionGeometry.clamped(rect, to: bounds)
            }
        case .none:
            return
        }
        needsDisplay = true
    }

    private func resized(
        _ annotation: Annotation, handle: Handle, to point: CGPoint
    ) -> Annotation {
        var copy = annotation
        let rect = annotation.rect
        switch handle {
        case .start:
            copy.start = point
        case .end:
            copy.end = point
        case .corner(let index):
            // The dragged corner follows the mouse; the opposite corner stays.
            let anchor: CGPoint
            switch index {
            case 0: anchor = CGPoint(x: rect.maxX, y: rect.maxY)
            case 1: anchor = CGPoint(x: rect.minX, y: rect.maxY)
            case 2: anchor = CGPoint(x: rect.maxX, y: rect.minY)
            default: anchor = CGPoint(x: rect.minX, y: rect.minY)
            }
            copy.start = anchor
            copy.end = point
        }
        return copy
    }

    override func mouseUp(with event: NSEvent) {
        switch dragMode {
        case .create:
            if let draft, isMeaningful(draft) {
                viewModel.commit(viewModel.state.adding(draft))
                viewModel.selectedID = draft.id
                viewModel.tool = .select
            }
            draft = nil
        case .move, .resize:
            if let transient {
                viewModel.commit(viewModel.state.updating(transient))
            }
            transient = nil
        case .crop:
            if let crop = draftCrop, SelectionGeometry.meetsMinimumSize(crop) {
                viewModel.commit(viewModel.state.withCrop(crop))
            } else {
                viewModel.commit(viewModel.state.withCrop(nil))
            }
            draftCrop = nil
            viewModel.tool = .select
        case .none:
            break
        }
        dragMode = .none
        needsDisplay = true
    }

    private func isMeaningful(_ annotation: Annotation) -> Bool {
        switch annotation.kind {
        case .counter:
            return true
        case .pen, .highlighter:
            return annotation.points.count > 1
        default:
            return AnnotationHitTester.distance(annotation.start, annotation.end) > 3
        }
    }

    // MARK: - Text editing

    private func editExistingText(_ annotation: Annotation) {
        editingTextID = annotation.id
        draft = nil
        presentTextField(for: annotation)
    }

    private func beginTextEditing(_ annotation: Annotation) {
        editingTextID = annotation.id
        draft = annotation
        presentTextField(for: annotation)
    }

    private func presentTextField(for annotation: Annotation) {

        let field = NSTextField(string: annotation.text)
        field.isBordered = true
        field.isBezeled = false
        field.focusRingType = .default
        field.backgroundColor = NSColor.black.withAlphaComponent(0.25)
        field.textColor = AnnotationRenderer.nsColor(annotation.style.color)
        field.font = NSFont.systemFont(
            ofSize: annotation.style.fontSize * fitScale, weight: .semibold)
        field.delegate = self
        let origin = toView(annotation.start)
        field.frame = CGRect(
            x: origin.x, y: origin.y, width: max(160, 30 * fitScale), height:
            annotation.style.fontSize * fitScale + 10)
        addSubview(field)
        window?.makeFirstResponder(field)
        textField = field
        needsDisplay = true
    }

    func controlTextDidEndEditing(_ notification: Notification) {
        commitTextEditingIfNeeded()
    }

    func control(
        _ control: NSControl, textView: NSTextView, doCommandBy selector: Selector
    ) -> Bool {
        if selector == #selector(insertNewline(_:)) {
            commitTextEditingIfNeeded()
            return true
        }
        if selector == #selector(cancelOperation(_:)) {
            cancelTextEditing()
            return true
        }
        return false
    }

    private func commitTextEditingIfNeeded() {
        guard let field = textField, let id = editingTextID else { return }
        let text = field.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        defer { tearDownTextField() }

        if var annotation = draft, annotation.id == id {
            guard !text.isEmpty else { return }
            annotation.text = text
            annotation.end = measuredEnd(for: annotation, text: text)
            viewModel.commit(viewModel.state.adding(annotation))
            viewModel.selectedID = annotation.id
            viewModel.tool = .select
        } else if var existing = viewModel.state.annotation(with: id) {
            if text.isEmpty {
                viewModel.commit(viewModel.state.removing(id))
            } else {
                existing.text = text
                existing.end = measuredEnd(for: existing, text: text)
                viewModel.commit(viewModel.state.updating(existing))
            }
        }
    }

    private func measuredEnd(for annotation: Annotation, text: String) -> CGPoint {
        var probe = annotation
        probe.text = text
        let size = AnnotationRenderer.textDisplaySize(probe)
        return CGPoint(
            x: annotation.start.x + size.width,
            y: annotation.start.y + size.height)
    }

    private func cancelTextEditing() {
        tearDownTextField()
    }

    private func tearDownTextField() {
        textField?.removeFromSuperview()
        textField = nil
        editingTextID = nil
        draft = nil
        window?.makeFirstResponder(self)
        needsDisplay = true
    }

    // MARK: - Keyboard

    override func keyDown(with event: NSEvent) {
        switch event.keyCode {
        case 51, 117:  // backspace, forward delete
            viewModel.deleteSelection()
        case 53:  // escape
            if viewModel.selectedID != nil {
                viewModel.selectedID = nil
                needsDisplay = true
            } else {
                window?.performClose(nil)
            }
        default:
            super.keyDown(with: event)
        }
    }

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        guard event.modifierFlags.contains(.command) else {
            return super.performKeyEquivalent(with: event)
        }
        switch event.charactersIgnoringModifiers?.lowercased() {
        case "z":
            if event.modifierFlags.contains(.shift) {
                viewModel.redo()
            } else {
                viewModel.undo()
            }
            return true
        case "c":
            viewModel.copyToClipboard()
            return true
        case "s":
            NotificationCenter.default.post(
                name: .editorSaveRequested, object: viewModel)
            return true
        case "w":
            window?.performClose(nil)
            return true
        default:
            return super.performKeyEquivalent(with: event)
        }
    }
}

extension Notification.Name {
    static let editorSaveRequested = Notification.Name("ioncapture.editorSave")
}
