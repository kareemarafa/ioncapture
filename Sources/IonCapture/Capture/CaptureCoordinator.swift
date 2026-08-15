import AppKit
import IonCaptureCore
import UserNotifications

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

    private let countdownOverlay = CountdownOverlay()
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
            let frozen = await frozenScreens()
            guard let selection = await overlay.selectArea(frozen: frozen) else {
                return
            }
            historyStore.recordAreaSelection(
                LastAreaSelection(rect: selection.globalRect, displayID: selection.displayID))
            await runTimerIfConfigured()
            let captured: CapturedImage
            if let frozenImage = frozen[selection.displayID],
               settingsProvider().timerSeconds == 0 {
                // Frozen mode captures what the user saw, not the live screen.
                captured = croppedFromFrozen(
                    frozenImage, selection: selection)
            } else {
                captured = try await engine.captureArea(
                    globalRect: selection.globalRect,
                    displayID: selection.displayID,
                    scale: selection.scale)
            }
            router.handle(captured)
        }
    }

    func captureWindow() {
        run { [self] in
            guard let selection = await overlay.selectWindow() else { return }
            await runTimerIfConfigured()
            let captured = try await engine.captureWindow(
                windowID: selection.windowID, scale: selection.scale)
            router.handle(framedWindowCapture(captured))
        }
    }

    func captureFullscreen() {
        run { [self] in
            await runTimerIfConfigured()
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

    /// One hotkey for everything: area selection with an in-overlay switch to
    /// window / fullscreen, and Enter to repeat the previous area.
    func captureAllInOne() {
        run { [self] in
            let frozen = await frozenScreens()
            let result = await overlay.selectAllInOne(
                previous: historyStore.lastAreaSelection, frozen: frozen)
            switch result {
            case nil:
                return
            case .area(let selection):
                historyStore.recordAreaSelection(LastAreaSelection(
                    rect: selection.globalRect, displayID: selection.displayID))
                await runTimerIfConfigured()
                let captured: CapturedImage
                if let frozenImage = frozen[selection.displayID],
                   settingsProvider().timerSeconds == 0 {
                    captured = croppedFromFrozen(frozenImage, selection: selection)
                } else {
                    captured = try await engine.captureArea(
                        globalRect: selection.globalRect,
                        displayID: selection.displayID,
                        scale: selection.scale)
                }
                router.handle(captured)
            case .window(let selection):
                await runTimerIfConfigured()
                let captured = try await engine.captureWindow(
                    windowID: selection.windowID, scale: selection.scale)
                router.handle(framedWindowCapture(captured))
            case .fullscreen(let displayID, let scale):
                await runTimerIfConfigured()
                let captured = try await engine.captureDisplay(
                    displayID: displayID,
                    scale: scale,
                    showsCursor: settingsProvider().showCursorInFullscreen)
                router.handle(captured)
            }
        }
    }

    // MARK: - Capture helpers

    /// Frozen per-display images for the selection overlay (empty when the
    /// freeze preference is off).
    private func frozenScreens() async -> [CGDirectDisplayID: CGImage] {
        guard settingsProvider().freezeScreenDuringSelection else { return [:] }
        var map: [CGDirectDisplayID: CGImage] = [:]
        for screen in NSScreen.screens {
            if let shot = try? await engine.captureDisplay(
                displayID: screen.displayID,
                scale: screen.backingScaleFactor,
                showsCursor: false) {
                map[screen.displayID] = shot.image
            }
        }
        return map
    }

    /// Crops the selection out of the already-captured frozen display image.
    private func croppedFromFrozen(
        _ frozenImage: CGImage, selection: AreaSelection
    ) -> CapturedImage {
        let scale = selection.scale
        guard let screen = NSScreen.screens.first(
            where: { $0.displayID == selection.displayID }) else {
            return CapturedImage(image: frozenImage, scale: scale)
        }
        let displayTopLeft = SelectionOverlayController.globalTopLeftRect(
            localRect: CGRect(origin: .zero, size: screen.frame.size), on: screen)
        let local = selection.globalRect.offsetBy(
            dx: -displayTopLeft.minX, dy: -displayTopLeft.minY)
        let aligned = SelectionGeometry.pixelAligned(local, scale: scale)
        let pixelRect = CGRect(
            x: aligned.minX * scale, y: aligned.minY * scale,
            width: aligned.width * scale, height: aligned.height * scale)
        let cropped = frozenImage.cropping(to: pixelRect.integral) ?? frozenImage
        return CapturedImage(image: cropped, scale: scale)
    }

    /// Applies the window-capture frame: shadow, padding, background.
    private func framedWindowCapture(_ captured: CapturedImage) -> CapturedImage {
        let settings = settingsProvider()
        var background = settings.windowCaptureBackground
        if case .jpeg = settings.format, background == .clear {
            background = .white  // JPEG has no alpha channel
        }
        // A shadow needs room to render; guarantee margin when it's on.
        let padding = settings.windowCaptureShadow
            ? max(CGFloat(settings.windowCapturePadding), 24)
            : CGFloat(settings.windowCapturePadding)
        let framed = ImagePadder.composited(
            captured.image, scale: captured.scale, padding: padding,
            background: background, shadow: settings.windowCaptureShadow)
        return CapturedImage(image: framed, scale: captured.scale)
    }

    /// Self-timer from Preferences, applied to every capture mode.
    private func runTimerIfConfigured() async {
        let seconds = Int(settingsProvider().timerSeconds)
        guard seconds > 0 else { return }
        let screen = screenUnderMouse()
        for remaining in stride(from: seconds, to: 0, by: -1) {
            onCountdownTick?(remaining)
            countdownOverlay.show(remaining, on: screen)
            try? await Task.sleep(for: .seconds(1))
        }
        countdownOverlay.hide()
        onCountdownTick?(nil)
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

    /// Select an area over scrollable content; auto-scroll and stitch.
    func captureScrolling() {
        run { [self] in
            guard ScrollingCapture.ensureAccessibilityPermission() else { return }
            // Live (unfrozen) selection: we're about to scroll the content.
            guard let selection = await overlay.selectArea() else { return }
            guard let captured = try await ScrollingCapture.run(
                selection: selection, engine: engine)
            else { return }
            router.handle(captured)
        }
    }

    /// Select an area, OCR it on-device, put the text on the clipboard.
    func captureText() {
        run { [self] in
            guard let selection = await overlay.selectArea() else { return }
            let captured = try await engine.captureArea(
                globalRect: selection.globalRect,
                displayID: selection.displayID,
                scale: selection.scale)
            let text = try await TextRecognizer.recognizeText(in: captured.image)
            guard !text.isEmpty else {
                showInfo(
                    "No text found",
                    "The selected area didn't contain any recognizable text.")
                return
            }

            let pasteboard = NSPasteboard.general
            pasteboard.clearContents()
            pasteboard.setString(text, forType: .string)

            if settingsProvider().playSound {
                CaptureSoundPlayer.play()
            }
            postTextNotification(text)
        }
    }

    private func postTextNotification(_ text: String) {
        guard Bundle.main.bundleIdentifier != nil else { return }
        let content = UNMutableNotificationContent()
        content.title = "Text copied to clipboard"
        content.body = String(text.prefix(120))
        UNUserNotificationCenter.current().add(
            UNNotificationRequest(
                identifier: UUID().uuidString, content: content, trigger: nil))
    }

    func captureFullscreenAfterDelay(seconds: Int) {
        run { [self] in
            let countdownScreen = screenUnderMouse()
            for remaining in stride(from: seconds, to: 0, by: -1) {
                onCountdownTick?(remaining)
                countdownOverlay.show(remaining, on: countdownScreen)
                try await Task.sleep(for: .seconds(1))
            }
            countdownOverlay.hide()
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
                countdownOverlay.hide()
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
