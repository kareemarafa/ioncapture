import AppKit
import IonCaptureCore

/// Orchestrates every capture mode: permission check, overlay/selection,
/// engine call, then hand-off to the post-capture router.
@MainActor
final class CaptureCoordinator {

    private let engine: CaptureEngine
    private let overlay: SelectionOverlayController
    private let permissionGuard: PermissionGuard
    private let router: PostCaptureRouter
    private let historyStore: HistoryStore
    private let settingsProvider: () -> AppSettings

    /// Reports timed-capture countdown state (seconds left, nil = done).
    var onCountdownTick: ((Int?) -> Void)?

    private var isCapturing = false

    init(
        engine: CaptureEngine,
        overlay: SelectionOverlayController,
        permissionGuard: PermissionGuard,
        router: PostCaptureRouter,
        historyStore: HistoryStore,
        settingsProvider: @escaping () -> AppSettings
    ) {
        self.engine = engine
        self.overlay = overlay
        self.permissionGuard = permissionGuard
        self.router = router
        self.historyStore = historyStore
        self.settingsProvider = settingsProvider
    }

    // MARK: - Modes

    func captureArea() {
        run { [self] in
            guard let selection = await overlay.selectArea() else { return }
            historyStore.recordAreaSelection(
                LastAreaSelection(rect: selection.globalRect, displayID: selection.displayID))
            let captured = try await engine.captureArea(
                globalRect: selection.globalRect,
                displayID: selection.displayID,
                scale: selection.scale)
            router.handle(captured)
        }
    }

    func captureWindow() {
        run { [self] in
            guard let selection = await overlay.selectWindow() else { return }
            let captured = try await engine.captureWindow(
                windowID: selection.windowID, scale: selection.scale)
            router.handle(captured)
        }
    }

    func captureFullscreen() {
        run { [self] in
            let settings = settingsProvider()
            let screens = settings.captureAllDisplays
                ? NSScreen.screens
                : [screenUnderMouse()]
            for screen in screens {
                let captured = try await engine.captureDisplay(
                    displayID: screen.displayID,
                    scale: screen.backingScaleFactor,
                    showsCursor: settings.showCursorInFullscreen)
                router.handle(captured)
            }
        }
    }

    func capturePreviousArea() {
        run { [self] in
            guard let last = historyStore.lastAreaSelection, last.isPlausible else {
                showInfo(
                    "No previous area",
                    "Capture an area first — then this repeats it instantly.")
                return
            }
            let screen = NSScreen.screens.first { $0.displayID == last.displayID }
            let captured = try await engine.captureArea(
                globalRect: last.rect,
                displayID: last.displayID,
                scale: screen?.backingScaleFactor ?? 2)
            router.handle(captured)
        }
    }

    func captureFullscreenAfterDelay(seconds: Int) {
        run { [self] in
            for remaining in stride(from: seconds, to: 0, by: -1) {
                onCountdownTick?(remaining)
                try await Task.sleep(for: .seconds(1))
            }
            onCountdownTick?(nil)
            let settings = settingsProvider()
            let screen = screenUnderMouse()
            let captured = try await engine.captureDisplay(
                displayID: screen.displayID,
                scale: screen.backingScaleFactor,
                showsCursor: settings.showCursorInFullscreen)
            router.handle(captured)
        }
    }

    // MARK: - Shared plumbing

    /// Serializes captures, checks permission, and turns thrown errors into
    /// alerts. Overlay cancellation returns without side effects.
    private func run(_ body: @escaping () async throws -> Void) {
        guard !isCapturing else { return }
        isCapturing = true
        Task { @MainActor in
            defer {
                isCapturing = false
                onCountdownTick?(nil)
            }
            guard await permissionGuard.ensurePermission() else { return }
            do {
                try await body()
            } catch {
                showError(error)
            }
        }
    }

    private func screenUnderMouse() -> NSScreen {
        let mouse = NSEvent.mouseLocation
        return NSScreen.screens.first { $0.frame.contains(mouse) }
            ?? NSScreen.main
            ?? NSScreen.screens[0]
    }

    private func showError(_ error: Error) {
        let alert = NSAlert()
        alert.messageText = "Capture failed"
        alert.informativeText = error.localizedDescription
        NSApp.activate(ignoringOtherApps: true)
        alert.runModal()
    }

    private func showInfo(_ title: String, _ message: String) {
        let alert = NSAlert()
        alert.messageText = title
        alert.informativeText = message
        NSApp.activate(ignoringOtherApps: true)
        alert.runModal()
    }
}
