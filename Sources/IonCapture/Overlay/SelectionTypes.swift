import AppKit

/// Finished area selection, in global top-left-origin points (CG coordinates).
struct AreaSelection {
    let globalRect: CGRect
    let displayID: CGDirectDisplayID
    let scale: CGFloat
}

/// A window chosen in window-pick mode.
struct WindowSelection {
    let windowID: CGWindowID
    let scale: CGFloat
}

/// Recreation of the macOS screenshot crosshair cursor.
/// Ported from better-shot's CrosshairCursor (BSD-3, see THIRD_PARTY_LICENSES.md).
@MainActor
enum CrosshairCursorFactory {

    static func make() -> NSCursor {
        let size: CGFloat = 40
        let center = size / 2
        let lineLength: CGFloat = 16
        let gap: CGFloat = 4

        let image = NSImage(size: NSSize(width: size, height: size))
        image.lockFocus()
        NSGraphicsContext.current?.shouldAntialias = true

        let shadow = NSShadow()
        shadow.shadowColor = NSColor.black.withAlphaComponent(0.5)
        shadow.shadowOffset = NSSize(width: 0, height: -0.5)
        shadow.shadowBlurRadius = 1.5
        shadow.set()

        NSColor.white.setStroke()
        let path = NSBezierPath()
        path.lineWidth = 1.5
        path.lineCapStyle = .round
        path.move(to: NSPoint(x: center - lineLength, y: center))
        path.line(to: NSPoint(x: center - gap, y: center))
        path.move(to: NSPoint(x: center + gap, y: center))
        path.line(to: NSPoint(x: center + lineLength, y: center))
        path.move(to: NSPoint(x: center, y: center - lineLength))
        path.line(to: NSPoint(x: center, y: center - gap))
        path.move(to: NSPoint(x: center, y: center + gap))
        path.line(to: NSPoint(x: center, y: center + lineLength))
        path.stroke()

        let plus = NSBezierPath()
        plus.lineWidth = 1.5
        plus.lineCapStyle = .round
        let plusSize: CGFloat = 2.5
        plus.move(to: NSPoint(x: center - plusSize, y: center))
        plus.line(to: NSPoint(x: center + plusSize, y: center))
        plus.move(to: NSPoint(x: center, y: center - plusSize))
        plus.line(to: NSPoint(x: center, y: center + plusSize))
        plus.stroke()

        image.unlockFocus()
        return NSCursor(image: image, hotSpot: NSPoint(x: center, y: center))
    }
}
