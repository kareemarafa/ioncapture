import AppKit
import IonCaptureCore

/// Window-pick mode: dims the screen, highlights the window under the cursor,
/// click captures it, Escape cancels.
final class WindowPickerView: NSView {

    private let screen: NSScreen
    private let onPick: (HitTestWindow, NSScreen) -> Void
    private let onCancel: () -> Void

    private var windows: [HitTestWindow] = []
    private var hoveredWindow: HitTestWindow?
    private var trackingArea: NSTrackingArea?

    init(
        screen: NSScreen,
        onPick: @escaping (HitTestWindow, NSScreen) -> Void,
        onCancel: @escaping () -> Void
    ) {
        self.screen = screen
        self.onPick = onPick
        self.onCancel = onCancel
        super.init(frame: CGRect(origin: .zero, size: screen.frame.size))
        self.windows = WindowHitTester.capturableWindows()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("not used") }

    override var acceptsFirstResponder: Bool { true }

    // Same first-click issue as AreaSelectionView: picking a window on the
    // non-key screen must work on the first click.
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        window?.makeFirstResponder(self)
        updateTrackingAreas()
        refreshHover(with: NSEvent.mouseLocation)
    }

    override func updateTrackingAreas() {
        if let trackingArea { removeTrackingArea(trackingArea) }
        let area = NSTrackingArea(
            rect: bounds,
            options: [.mouseMoved, .activeAlways, .inVisibleRect],
            owner: self,
            userInfo: nil)
        addTrackingArea(area)
        trackingArea = area
        super.updateTrackingAreas()
    }

    // MARK: - Hover tracking

    /// `globalCocoaPoint` is in global Cocoa coordinates (bottom-left origin).
    private func refreshHover(with globalCocoaPoint: NSPoint) {
        // Refresh z-order each move so newly focused windows highlight correctly.
        windows = WindowHitTester.capturableWindows()
        let primaryHeight = NSScreen.screens.first?.frame.maxY ?? screen.frame.maxY
        let globalTopLeft = CGPoint(
            x: globalCocoaPoint.x, y: primaryHeight - globalCocoaPoint.y)
        hoveredWindow = WindowHitTester.window(at: globalTopLeft, in: windows)
        needsDisplay = true
    }

    /// Converts a window's global top-left bounds into this view's local
    /// Cocoa coordinates for drawing.
    private func localRect(for windowBounds: CGRect) -> CGRect {
        let primaryHeight = NSScreen.screens.first?.frame.maxY ?? screen.frame.maxY
        let globalCocoa = SelectionGeometry.flippedToTopLeft(
            windowBounds, referenceHeight: primaryHeight)
        return globalCocoa.offsetBy(
            dx: -screen.frame.origin.x, dy: -screen.frame.origin.y)
    }

    // MARK: - Drawing

    override func draw(_ dirtyRect: NSRect) {
        NSColor.black.withAlphaComponent(0.3).setFill()
        bounds.fill()

        guard let hovered = hoveredWindow else { return }
        let rect = localRect(for: hovered.bounds).intersection(bounds)
        guard !rect.isNull, !rect.isEmpty else { return }

        NSColor.controlAccentColor.withAlphaComponent(0.25).setFill()
        rect.fill(using: .copy)
        NSColor.controlAccentColor.setStroke()
        let border = NSBezierPath(rect: rect)
        border.lineWidth = 2
        border.stroke()

        drawAppLabel(for: hovered, in: rect)
    }

    private func drawAppLabel(for window: HitTestWindow, in rect: CGRect) {
        let text = window.title.isEmpty
            ? window.appName
            : "\(window.appName) — \(window.title)"
        guard !text.isEmpty else { return }

        let label = text as NSString
        let attributes: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 12, weight: .medium),
            .foregroundColor: NSColor.white,
        ]
        var size = label.size(withAttributes: attributes)
        size.width = min(size.width, rect.width - 24)
        guard size.width > 0 else { return }

        let labelRect = CGRect(
            x: rect.midX - size.width / 2 - 8,
            y: rect.midY - size.height / 2 - 4,
            width: size.width + 16,
            height: size.height + 8)
        NSColor.black.withAlphaComponent(0.7).setFill()
        NSBezierPath(roundedRect: labelRect, xRadius: 6, yRadius: 6).fill()
        label.draw(
            in: labelRect.insetBy(dx: 8, dy: 4).integral,
            withAttributes: attributes)
    }

    // MARK: - Events

    override func mouseMoved(with event: NSEvent) {
        refreshHover(with: NSEvent.mouseLocation)
    }

    override func mouseDown(with event: NSEvent) {
        if let hovered = hoveredWindow {
            onPick(hovered, screen)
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
