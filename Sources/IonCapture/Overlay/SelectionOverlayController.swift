import AppKit
import IonCaptureCore

/// Full-screen selection overlay: one borderless window per display.
/// Structure ported from better-shot's RegionSelectionOverlay (BSD-3, see
/// THIRD_PARTY_LICENSES.md), extended with a window-pick mode.
@MainActor
final class SelectionOverlayController {

    private var overlayWindows: [OverlayWindow] = []
    private var areaContinuation: CheckedContinuation<AreaSelection?, Never>?
    private var windowContinuation: CheckedContinuation<WindowSelection?, Never>?
    private var isActive = false

    /// Cross-display crosshair drag selection. Returns nil when cancelled.
    func selectArea() async -> AreaSelection? {
        guard !isActive else { return nil }
        isActive = true
        return await withCheckedContinuation { continuation in
            areaContinuation = continuation
            presentOverlays(mode: .area)
        }
    }

    /// Hover-highlight window picking. Returns nil when cancelled.
    func selectWindow() async -> WindowSelection? {
        guard !isActive else { return nil }
        isActive = true
        return await withCheckedContinuation { continuation in
            windowContinuation = continuation
            presentOverlays(mode: .window)
        }
    }

    // MARK: - Overlay lifecycle

    private enum Mode {
        case area
        case window
    }

    private func presentOverlays(mode: Mode) {
        let cursor = CrosshairCursorFactory.make()

        for screen in NSScreen.screens {
            let window = OverlayWindow(
                contentRect: screen.frame,
                styleMask: .borderless,
                backing: .buffered,
                defer: false)
            window.isOpaque = false
            window.backgroundColor = .clear
            window.level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.maximumWindow)))
            window.hasShadow = false
            window.ignoresMouseEvents = false
            window.acceptsMouseMovedEvents = true
            window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]

            let view: NSView
            switch mode {
            case .area:
                view = AreaSelectionView(
                    screen: screen,
                    cursor: cursor,
                    onSelect: { [weak self] localRect, screen in
                        self?.finishArea(localRect: localRect, screen: screen)
                    },
                    onCancel: { [weak self] in self?.cancel() })
            case .window:
                view = WindowPickerView(
                    screen: screen,
                    onPick: { [weak self] window, screen in
                        self?.finishWindow(window, screen: screen)
                    },
                    onCancel: { [weak self] in self?.cancel() })
            }

            window.contentView = view
            window.makeKeyAndOrderFront(nil)
            overlayWindows.append(window)
        }

        NSApp.activate(ignoringOtherApps: true)
        if mode == .area {
            cursor.push()
        }
    }

    private func finishArea(localRect: CGRect, screen: NSScreen) {
        NSCursor.pop()
        let selection = AreaSelection(
            globalRect: Self.globalTopLeftRect(localRect: localRect, on: screen),
            displayID: screen.displayID,
            scale: screen.backingScaleFactor)
        tearDown()
        areaContinuation?.resume(returning: selection)
        areaContinuation = nil
    }

    private func finishWindow(_ window: HitTestWindow, screen: NSScreen) {
        let selection = WindowSelection(
            windowID: window.windowID, scale: screen.backingScaleFactor)
        tearDown()
        windowContinuation?.resume(returning: selection)
        windowContinuation = nil
    }

    private func cancel() {
        if areaContinuation != nil { NSCursor.pop() }
        tearDown()
        areaContinuation?.resume(returning: nil)
        areaContinuation = nil
        windowContinuation?.resume(returning: nil)
        windowContinuation = nil
    }

    private func tearDown() {
        for window in overlayWindows {
            window.orderOut(nil)
            window.contentView = nil
        }
        overlayWindows.removeAll()
        isActive = false
    }

    /// Converts a rect in a screen's local Cocoa coordinates (bottom-left
    /// origin) to global top-left-origin points matching SCDisplay.frame.
    static func globalTopLeftRect(localRect: CGRect, on screen: NSScreen) -> CGRect {
        let primaryHeight = NSScreen.screens.first?.frame.maxY ?? screen.frame.maxY
        let globalCocoa = localRect.offsetBy(
            dx: screen.frame.origin.x, dy: screen.frame.origin.y)
        return SelectionGeometry.flippedToTopLeft(
            globalCocoa, referenceHeight: primaryHeight)
    }
}

/// Borderless key-able window that swallows AppKit cursor resets
/// (better-shot's OverlayWindow trick, BSD-3).
final class OverlayWindow: NSWindow {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }
    override func cursorUpdate(with event: NSEvent) {}
}

extension NSScreen {
    var displayID: CGDirectDisplayID {
        let key = NSDeviceDescriptionKey("NSScreenNumber")
        return deviceDescription[key] as? CGDirectDisplayID ?? 0
    }
}
