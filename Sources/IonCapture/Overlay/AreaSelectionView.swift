import AppKit
import IonCaptureCore

/// Dimmed layer with crosshair guides, drag rectangle and W×H readout.
/// With a frozen screen image it also shows the selection undimmed and a
/// pixel loupe next to the cursor. Drawing and event handling ported from
/// better-shot's SelectionView (BSD-3, see THIRD_PARTY_LICENSES.md).
final class AreaSelectionView: NSView {

    private var dragStart: NSPoint?
    private var dragCurrent: NSPoint?
    private var mouseLocation: NSPoint?
    private var trackingArea: NSTrackingArea?

    private let screen: NSScreen
    private let crosshairCursor: NSCursor
    private let frozenImage: NSImage?
    /// All-In-One: the previous selection, confirmable with Enter.
    private let initialRect: CGRect?
    private let onSelect: (CGRect, NSScreen) -> Void
    private let onCancel: () -> Void

    // Held for the app's lifetime on purpose. On macOS 27.2, letting this font
    // deallocate between redraws and requesting it again can make CoreText
    // throw ("attempt to insert nil object") while measuring the label.
    private static let dimensionLabelFont = NSFont.monospacedSystemFont(
        ofSize: 11, weight: .medium)

    init(
        screen: NSScreen,
        cursor: NSCursor,
        frozenImage: NSImage? = nil,
        initialRect: CGRect? = nil,
        onSelect: @escaping (CGRect, NSScreen) -> Void,
        onCancel: @escaping () -> Void
    ) {
        self.screen = screen
        self.crosshairCursor = cursor
        self.frozenImage = frozenImage
        self.initialRect = initialRect
        self.onSelect = onSelect
        self.onCancel = onCancel
        super.init(frame: CGRect(origin: .zero, size: screen.frame.size))
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("not used") }

    override var acceptsFirstResponder: Bool { true }

    // One overlay window exists per screen but only one can be key. Without
    // this, the first click on another screen's overlay is consumed to make
    // that window key and the drag never starts.
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        window?.makeFirstResponder(self)
        updateTrackingAreas()
    }

    override func updateTrackingAreas() {
        if let trackingArea { removeTrackingArea(trackingArea) }
        let area = NSTrackingArea(
            rect: bounds,
            options: [.mouseMoved, .mouseEnteredAndExited, .activeAlways, .inVisibleRect],
            owner: self,
            userInfo: nil)
        addTrackingArea(area)
        trackingArea = area
        super.updateTrackingAreas()
    }

    override func resetCursorRects() {
        addCursorRect(bounds, cursor: crosshairCursor)
        crosshairCursor.set()
    }

    override func cursorUpdate(with event: NSEvent) {
        crosshairCursor.set()
    }

    // MARK: - Drawing

    override func draw(_ dirtyRect: NSRect) {
        if let frozenImage {
            frozenImage.draw(in: bounds)
        }
        NSColor.black.withAlphaComponent(0.3).setFill()
        bounds.fill()

        if let initialRect, dragStart == nil {
            drawInitialSelection(initialRect)
        }
        if let start = dragStart, let current = dragCurrent {
            drawSelection(start: start, current: current)
        } else if let mouse = mouseLocation {
            drawGuides(at: mouse)
            drawLoupe(at: mouse)
        }
    }

    private func drawGuides(at point: NSPoint) {
        NSColor.white.withAlphaComponent(0.4).setStroke()
        let path = NSBezierPath()
        path.lineWidth = 0.5
        path.move(to: NSPoint(x: point.x, y: bounds.minY))
        path.line(to: NSPoint(x: point.x, y: bounds.maxY))
        path.move(to: NSPoint(x: bounds.minX, y: point.y))
        path.line(to: NSPoint(x: bounds.maxX, y: point.y))
        path.stroke()
    }

    private func drawSelection(start: NSPoint, current: NSPoint) {
        let selection = SelectionGeometry.normalizedRect(from: start, to: current)
        guard selection.width > 2, selection.height > 2 else { return }

        punchThrough(selection)

        NSColor.white.setStroke()
        let border = NSBezierPath(rect: selection)
        border.lineWidth = 1.5
        border.stroke()

        drawDimensionLabel(for: selection)
        if let current = dragCurrent {
            drawLoupe(at: current)
        }
    }

    /// Reveals the selection at full brightness: frozen mode redraws the
    /// screenshot clipped to the rect; live mode clears to the real screen.
    private func punchThrough(_ selection: CGRect) {
        if let frozenImage {
            NSGraphicsContext.current?.saveGraphicsState()
            NSBezierPath(rect: selection).addClip()
            frozenImage.draw(in: bounds)
            NSGraphicsContext.current?.restoreGraphicsState()
        } else {
            NSColor.clear.setFill()
            selection.fill(using: .copy)
        }
    }

    private func drawInitialSelection(_ rect: CGRect) {
        punchThrough(rect)
        NSColor.controlAccentColor.setStroke()
        let border = NSBezierPath(rect: rect)
        border.lineWidth = 1.5
        border.setLineDash([6, 4], count: 2, phase: 0)
        border.stroke()

        let hint = "↩ to capture the previous area" as NSString
        let attributes: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 11, weight: .medium),
            .foregroundColor: NSColor.white,
        ]
        let size = hint.size(withAttributes: attributes)
        let hintRect = CGRect(
            x: rect.midX - size.width / 2 - 8,
            y: rect.minY - size.height - 10,
            width: size.width + 16,
            height: size.height + 6)
        NSColor.black.withAlphaComponent(0.7).setFill()
        NSBezierPath(roundedRect: hintRect, xRadius: 5, yRadius: 5).fill()
        hint.draw(
            at: NSPoint(x: hintRect.minX + 8, y: hintRect.minY + 3),
            withAttributes: attributes)
    }

    // MARK: - Loupe (needs frozen pixels)

    private func drawLoupe(at point: NSPoint) {
        guard let frozenImage else { return }

        let diameter: CGFloat = 110
        let zoom: CGFloat = 6
        var origin = NSPoint(x: point.x + 24, y: point.y + 24)
        if origin.x + diameter > bounds.maxX { origin.x = point.x - 24 - diameter }
        if origin.y + diameter > bounds.maxY { origin.y = point.y - 24 - diameter }
        let loupeRect = CGRect(
            x: origin.x, y: origin.y, width: diameter, height: diameter)

        NSGraphicsContext.current?.saveGraphicsState()
        let circle = NSBezierPath(ovalIn: loupeRect)
        circle.addClip()
        NSGraphicsContext.current?.cgContext.interpolationQuality = .none
        let sourceSide = diameter / zoom
        frozenImage.draw(
            in: loupeRect,
            from: CGRect(
                x: point.x - sourceSide / 2, y: point.y - sourceSide / 2,
                width: sourceSide, height: sourceSide),
            operation: .copy,
            fraction: 1)
        NSGraphicsContext.current?.restoreGraphicsState()

        // Center crosshair + rim.
        NSColor.white.withAlphaComponent(0.8).setStroke()
        let cross = NSBezierPath()
        cross.lineWidth = 1
        cross.move(to: NSPoint(x: loupeRect.midX, y: loupeRect.minY + 8))
        cross.line(to: NSPoint(x: loupeRect.midX, y: loupeRect.maxY - 8))
        cross.move(to: NSPoint(x: loupeRect.minX + 8, y: loupeRect.midY))
        cross.line(to: NSPoint(x: loupeRect.maxX - 8, y: loupeRect.midY))
        cross.stroke()
        let rim = NSBezierPath(ovalIn: loupeRect)
        rim.lineWidth = 2
        rim.stroke()
    }

    private func drawDimensionLabel(for selection: CGRect) {
        let width = Int(selection.width * screen.backingScaleFactor)
        let height = Int(selection.height * screen.backingScaleFactor)
        let label = "\(width) × \(height)" as NSString
        let attributes: [NSAttributedString.Key: Any] = [
            .font: Self.dimensionLabelFont,
            .foregroundColor: NSColor.white,
        ]
        let size = label.size(withAttributes: attributes)
        var labelRect = CGRect(
            x: selection.midX - size.width / 2 - 6,
            y: selection.minY - size.height - 8,
            width: size.width + 12,
            height: size.height + 4)
        if labelRect.minY < bounds.minY {
            labelRect.origin.y = selection.minY + 8
        }
        NSColor.black.withAlphaComponent(0.7).setFill()
        NSBezierPath(roundedRect: labelRect, xRadius: 4, yRadius: 4).fill()
        label.draw(
            at: NSPoint(x: labelRect.minX + 6, y: labelRect.minY + 2),
            withAttributes: attributes)
    }

    // MARK: - Events

    override func mouseEntered(with event: NSEvent) { crosshairCursor.set() }

    override func mouseMoved(with event: NSEvent) {
        crosshairCursor.set()
        mouseLocation = convert(event.locationInWindow, from: nil)
        needsDisplay = true
    }

    override func mouseDown(with event: NSEvent) {
        crosshairCursor.set()
        let location = convert(event.locationInWindow, from: nil)
        dragStart = location
        dragCurrent = location
        mouseLocation = nil
        needsDisplay = true
    }

    override func mouseDragged(with event: NSEvent) {
        crosshairCursor.set()
        dragCurrent = convert(event.locationInWindow, from: nil)
        needsDisplay = true
    }

    override func mouseUp(with event: NSEvent) {
        guard let start = dragStart else { return }
        let end = convert(event.locationInWindow, from: nil)
        let selection = SelectionGeometry.normalizedRect(from: start, to: end)
        if SelectionGeometry.meetsMinimumSize(selection) {
            onSelect(SelectionGeometry.clamped(selection, to: bounds), screen)
        } else {
            onCancel()
        }
    }

    override func keyDown(with event: NSEvent) {
        let escapeKeyCode: UInt16 = 53
        let returnKeyCode: UInt16 = 36
        let keypadEnterKeyCode: UInt16 = 76
        switch event.keyCode {
        case escapeKeyCode:
            onCancel()
        case returnKeyCode, keypadEnterKeyCode:
            if let initialRect {
                onSelect(
                    SelectionGeometry.clamped(initialRect, to: bounds), screen)
            }
        default:
            super.keyDown(with: event)
        }
    }
}
