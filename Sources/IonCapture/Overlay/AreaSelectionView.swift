import AppKit
import IonCaptureCore

/// Dimmed layer with crosshair guides, drag rectangle and W×H readout.
/// Drawing and event handling ported from better-shot's SelectionView (BSD-3,
/// see THIRD_PARTY_LICENSES.md).
final class AreaSelectionView: NSView {

    private var dragStart: NSPoint?
    private var dragCurrent: NSPoint?
    private var mouseLocation: NSPoint?
    private var trackingArea: NSTrackingArea?

    private let screen: NSScreen
    private let crosshairCursor: NSCursor
    private let onSelect: (CGRect, NSScreen) -> Void
    private let onCancel: () -> Void

    init(
        screen: NSScreen,
        cursor: NSCursor,
        onSelect: @escaping (CGRect, NSScreen) -> Void,
        onCancel: @escaping () -> Void
    ) {
        self.screen = screen
        self.crosshairCursor = cursor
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
        NSColor.black.withAlphaComponent(0.3).setFill()
        bounds.fill()

        if let start = dragStart, let current = dragCurrent {
            drawSelection(start: start, current: current)
        } else if let mouse = mouseLocation {
            drawGuides(at: mouse)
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

        NSColor.clear.setFill()
        selection.fill(using: .copy)

        NSColor.white.setStroke()
        let border = NSBezierPath(rect: selection)
        border.lineWidth = 1.5
        border.stroke()

        drawDimensionLabel(for: selection)
    }

    private func drawDimensionLabel(for selection: CGRect) {
        let width = Int(selection.width * screen.backingScaleFactor)
        let height = Int(selection.height * screen.backingScaleFactor)
        let label = "\(width) × \(height)" as NSString
        let attributes: [NSAttributedString.Key: Any] = [
            .font: NSFont.monospacedSystemFont(ofSize: 11, weight: .medium),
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
        if event.keyCode == escapeKeyCode {
            onCancel()
        }
    }
}
