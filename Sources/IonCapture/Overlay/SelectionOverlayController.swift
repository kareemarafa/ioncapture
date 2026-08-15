import AppKit
import IonCaptureCore
import SwiftUI

/// Result of All-In-One mode: one hotkey, any capture kind.
enum AllInOneResult {
    case area(AreaSelection)
    case window(WindowSelection)
    case fullscreen(CGDirectDisplayID, CGFloat)
}

/// Full-screen selection overlay: one borderless window per display.
/// Structure ported from better-shot's RegionSelectionOverlay (BSD-3, see
/// THIRD_PARTY_LICENSES.md), extended with window-pick mode, frozen-screen
/// backdrops with a loupe, and All-In-One mode.
@MainActor
final class SelectionOverlayController {

    private var overlayWindows: [(window: OverlayWindow, screen: NSScreen)] = []
    private var areaContinuation: CheckedContinuation<AreaSelection?, Never>?
    private var windowContinuation: CheckedContinuation<WindowSelection?, Never>?
    private var allInOneContinuation: CheckedContinuation<AllInOneResult?, Never>?
    private var frozenImages: [CGDirectDisplayID: CGImage] = [:]
    private var previousSelection: LastAreaSelection?
    private var modeBar: NSView?
    private var cursorPushed = false
    private var isActive = false

    /// Cross-display crosshair drag selection. Returns nil when cancelled.
    func selectArea(
        frozen: [CGDirectDisplayID: CGImage] = [:]
    ) async -> AreaSelection? {
        guard !isActive else { return nil }
        isActive = true
        frozenImages = frozen
        return await withCheckedContinuation { continuation in
            areaContinuation = continuation
            presentWindows()
            installContentViews(mode: .area)
        }
    }

    /// Hover-highlight window picking. Returns nil when cancelled.
    func selectWindow() async -> WindowSelection? {
        guard !isActive else { return nil }
        isActive = true
        return await withCheckedContinuation { continuation in
            windowContinuation = continuation
            presentWindows()
            installContentViews(mode: .window)
        }
    }

    /// All-In-One: area selection with a mode bar to switch to window or
    /// fullscreen, and Enter to repeat the previous area selection.
    func selectAllInOne(
        previous: LastAreaSelection?,
        frozen: [CGDirectDisplayID: CGImage] = [:]
    ) async -> AllInOneResult? {
        guard !isActive else { return nil }
        isActive = true
        frozenImages = frozen
        previousSelection = previous
        return await withCheckedContinuation { continuation in
            allInOneContinuation = continuation
            presentWindows()
            installContentViews(mode: .area)
        }
    }

    // MARK: - Overlay lifecycle

    private enum Mode {
        case area
        case window
    }

    private func presentWindows() {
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
            overlayWindows.append((window, screen))
        }
        NSApp.activate(ignoringOtherApps: true)
    }

    private func installContentViews(mode: Mode) {
        setCursorPushed(mode == .area)

        for (window, screen) in overlayWindows {
            let view: NSView
            switch mode {
            case .area:
                let frozen = frozenImages[screen.displayID].map { image in
                    NSImage(
                        cgImage: image,
                        size: CGSize(
                            width: screen.frame.width, height: screen.frame.height))
                }
                view = AreaSelectionView(
                    screen: screen,
                    cursor: CrosshairCursorFactory.make(),
                    frozenImage: frozen,
                    initialRect: initialRect(on: screen),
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
        }

        if allInOneContinuation != nil {
            installModeBar(activeMode: mode)
        }
    }

    /// Previous selection in a screen's local Cocoa coordinates (All-In-One
    /// only, and only on the display it was made on).
    private func initialRect(on screen: NSScreen) -> CGRect? {
        guard
            allInOneContinuation != nil,
            let previous = previousSelection,
            previous.isPlausible,
            previous.displayID == screen.displayID
        else {
            return nil
        }
        let primaryHeight = NSScreen.screens.first?.frame.maxY ?? screen.frame.maxY
        let globalCocoa = SelectionGeometry.flippedToTopLeft(
            previous.rect, referenceHeight: primaryHeight)
        return globalCocoa.offsetBy(
            dx: -screen.frame.origin.x, dy: -screen.frame.origin.y)
    }

    // MARK: - All-In-One mode bar

    private func installModeBar(activeMode: Mode) {
        modeBar?.removeFromSuperview()
        let mouse = NSEvent.mouseLocation
        guard let target = overlayWindows.first(where: {
            $0.screen.frame.contains(mouse)
        }) ?? overlayWindows.first else { return }

        let bar = NSHostingView(rootView: AllInOneBar(
            windowModeActive: activeMode == .window,
            onArea: { [weak self] in self?.installContentViews(mode: .area) },
            onWindow: { [weak self] in self?.installContentViews(mode: .window) },
            onFullscreen: { [weak self] in self?.finishFullscreen() },
            onCancel: { [weak self] in self?.cancel() }))
        bar.frame = NSRect(
            x: (target.screen.frame.width - 420) / 2, y: 40, width: 420, height: 56)
        bar.autoresizingMask = [.minXMargin, .maxXMargin, .maxYMargin]
        target.window.contentView?.addSubview(bar)
        modeBar = bar
    }

    // MARK: - Completion

    private func finishArea(localRect: CGRect, screen: NSScreen) {
        let selection = AreaSelection(
            globalRect: Self.globalTopLeftRect(localRect: localRect, on: screen),
            displayID: screen.displayID,
            scale: screen.backingScaleFactor)
        tearDown()
        areaContinuation?.resume(returning: selection)
        areaContinuation = nil
        allInOneContinuation?.resume(returning: .area(selection))
        allInOneContinuation = nil
    }

    private func finishWindow(_ window: HitTestWindow, screen: NSScreen) {
        let selection = WindowSelection(
            windowID: window.windowID, scale: screen.backingScaleFactor)
        tearDown()
        windowContinuation?.resume(returning: selection)
        windowContinuation = nil
        allInOneContinuation?.resume(returning: .window(selection))
        allInOneContinuation = nil
    }

    private func finishFullscreen() {
        let mouse = NSEvent.mouseLocation
        let screen = NSScreen.screens.first { $0.frame.contains(mouse) }
            ?? NSScreen.main
            ?? NSScreen.screens[0]
        tearDown()
        allInOneContinuation?.resume(
            returning: .fullscreen(screen.displayID, screen.backingScaleFactor))
        allInOneContinuation = nil
    }

    private func cancel() {
        tearDown()
        areaContinuation?.resume(returning: nil)
        areaContinuation = nil
        windowContinuation?.resume(returning: nil)
        windowContinuation = nil
        allInOneContinuation?.resume(returning: nil)
        allInOneContinuation = nil
    }

    private func tearDown() {
        setCursorPushed(false)
        modeBar?.removeFromSuperview()
        modeBar = nil
        for (window, _) in overlayWindows {
            window.orderOut(nil)
            window.contentView = nil
        }
        overlayWindows.removeAll()
        frozenImages = [:]
        previousSelection = nil
        isActive = false
    }

    private func setCursorPushed(_ pushed: Bool) {
        guard pushed != cursorPushed else { return }
        cursorPushed = pushed
        if pushed {
            CrosshairCursorFactory.make().push()
        } else {
            NSCursor.pop()
        }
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

// MARK: - All-In-One bar

private struct AllInOneBar: View {
    let windowModeActive: Bool
    let onArea: () -> Void
    let onWindow: () -> Void
    let onFullscreen: () -> Void
    let onCancel: () -> Void

    var body: some View {
        HStack(spacing: 6) {
            barButton("rectangle.dashed", "Area", active: !windowModeActive, onArea)
            barButton(
                "macwindow", "Window", active: windowModeActive, onWindow)
            barButton("rectangle.inset.filled", "Fullscreen", active: false,
                      onFullscreen)
            Divider().frame(height: 22)
            barButton("xmark", "Cancel", active: false, onCancel)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .background(.regularMaterial, in: Capsule())
        .overlay(Capsule().strokeBorder(.white.opacity(0.2), lineWidth: 0.5))
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func barButton(
        _ symbol: String, _ title: String, active: Bool,
        _ action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            VStack(spacing: 2) {
                Image(systemName: symbol).font(.system(size: 15))
                Text(title).font(.system(size: 9))
            }
            .frame(width: 76, height: 36)
        }
        .buttonStyle(.borderless)
        .background(
            active ? AnyShapeStyle(.selection) : AnyShapeStyle(.clear),
            in: RoundedRectangle(cornerRadius: 8))
    }
}
