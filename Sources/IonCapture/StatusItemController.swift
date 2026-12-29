import AppKit
import KeyboardShortcuts

/// The menu bar presence: capture actions, recent captures, preferences, quit.
@MainActor
final class StatusItemController: NSObject, NSMenuDelegate {

    private let statusItem: NSStatusItem
    private let coordinator: CaptureCoordinator
    private let historyStore: HistoryStore
    private let updates: UpdateController
    private let openPreferences: () -> Void

    init(
        coordinator: CaptureCoordinator,
        historyStore: HistoryStore,
        updates: UpdateController,
        openPreferences: @escaping () -> Void
    ) {
        self.statusItem = NSStatusBar.system.statusItem(
            withLength: NSStatusItem.variableLength)
        self.coordinator = coordinator
        self.historyStore = historyStore
        self.updates = updates
        self.openPreferences = openPreferences
        super.init()

        if let button = statusItem.button {
            button.image = Self.menuBarIcon()
        }

        let menu = NSMenu()
        menu.delegate = self
        statusItem.menu = menu

        coordinator.onCountdownTick = { [weak self] remaining in
            guard let button = self?.statusItem.button else { return }
            button.title = remaining.map { " \($0)" } ?? ""
        }
    }

    // Rebuild each time so the recent-captures list stays fresh.
    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()

        menu.addItem(makeCaptureItem(
            "All-In-One Capture", #selector(allInOne), shortcut: .allInOne))
        menu.addItem(makeCaptureItem(
            "Capture Area", #selector(captureArea), shortcut: .captureArea))
        menu.addItem(makeCaptureItem(
            "Capture Window", #selector(captureWindow), shortcut: .captureWindow))
        menu.addItem(makeCaptureItem(
            "Capture Fullscreen", #selector(captureFullscreen),
            shortcut: .captureFullscreen))
        menu.addItem(makeCaptureItem(
            "Capture Previous Area", #selector(capturePreviousArea),
            shortcut: .capturePreviousArea))
        menu.addItem(makeCaptureItem(
            "Scrolling Capture", #selector(captureScrolling),
            shortcut: .captureScrolling))
        menu.addItem(makeCaptureItem(
            "Copy Text (OCR)", #selector(captureText), shortcut: .captureText))
        menu.addItem(.separator())

        let timedMenu = NSMenu()
        timedMenu.addItem(makeItem("Capture Fullscreen in 3 Seconds", #selector(timed3)))
        timedMenu.addItem(makeItem("Capture Fullscreen in 10 Seconds", #selector(timed10)))
        let timedItem = NSMenuItem(title: "Timed Capture", action: nil, keyEquivalent: "")
        timedItem.submenu = timedMenu
        menu.addItem(timedItem)
        menu.addItem(.separator())

        let annotateItem = makeItem("Annotate Last Capture", #selector(annotateLast))
        annotateItem.isEnabled = !historyStore.history.entries.isEmpty
        menu.addItem(annotateItem)
        let pinItem = makeItem("Pin Last Capture", #selector(pinLast))
        pinItem.isEnabled = !historyStore.history.entries.isEmpty
        menu.addItem(pinItem)
        menu.addItem(makeRecentCapturesItem())
        menu.addItem(.separator())

        let preferencesItem = makeItem("Preferences…", #selector(showPreferences))
        preferencesItem.keyEquivalent = ","
        menu.addItem(preferencesItem)
        if updates.isAvailable {
            menu.addItem(makeItem(updates.status.menuTitle, #selector(updateApp)))
        }

        let quitItem = NSMenuItem(
            title: "Quit IonCapture",
            action: #selector(NSApplication.terminate(_:)),
            keyEquivalent: "q")
        menu.addItem(quitItem)
    }

    /// The app icon's marquee glyph as a template image (adapts to menu bar
    /// appearance); falls back to an SF Symbol when running unbundled.
    private static func menuBarIcon() -> NSImage? {
        if let path = Bundle.main.path(forResource: "MenuBarIcon", ofType: "tiff"),
           let image = NSImage(contentsOfFile: path) {
            image.isTemplate = true
            image.size = NSSize(width: 18, height: 18)
            return image
        }
        return NSImage(
            systemSymbolName: "camera.viewfinder",
            accessibilityDescription: "IonCapture")
    }

    // MARK: - Item builders

    private func makeItem(_ title: String, _ action: Selector) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: "")
        item.target = self
        return item
    }

    private func makeCaptureItem(
        _ title: String, _ action: Selector, shortcut: KeyboardShortcuts.Name
    ) -> NSMenuItem {
        let item = makeItem(title, action)
        item.setShortcut(for: shortcut)
        return item
    }

    private func makeRecentCapturesItem() -> NSMenuItem {
        let recentMenu = NSMenu()
        let entries = historyStore.prunedHistory().entries
        if entries.isEmpty {
            let empty = NSMenuItem(
                title: "No Captures Yet", action: nil, keyEquivalent: "")
            empty.isEnabled = false
            recentMenu.addItem(empty)
        } else {
            for url in entries {
                let item = NSMenuItem(
                    title: url.lastPathComponent,
                    action: #selector(revealRecent(_:)),
                    keyEquivalent: "")
                item.target = self
                item.representedObject = url
                recentMenu.addItem(item)
            }
        }
        let recentItem = NSMenuItem(
            title: "Recent Captures", action: nil, keyEquivalent: "")
        recentItem.submenu = recentMenu
        return recentItem
    }

    // MARK: - Actions

    @objc private func captureArea() { coordinator.captureArea() }
    @objc private func captureWindow() { coordinator.captureWindow() }
    @objc private func captureFullscreen() { coordinator.captureFullscreen() }
    @objc private func capturePreviousArea() { coordinator.capturePreviousArea() }
    @objc private func timed3() { coordinator.captureFullscreenAfterDelay(seconds: 3) }
    @objc private func timed10() { coordinator.captureFullscreenAfterDelay(seconds: 10) }
    @objc private func showPreferences() { openPreferences() }
    @objc private func updateApp() { updates.performMenuAction() }

    @objc private func captureText() { coordinator.captureText() }
    @objc private func allInOne() { coordinator.captureAllInOne() }
    @objc private func captureScrolling() { coordinator.captureScrolling() }

    @objc private func annotateLast() {
        guard let url = historyStore.prunedHistory().entries.first else { return }
        EditorWindowController.open(fileURL: url)
    }

    @objc private func pinLast() {
        guard let url = historyStore.prunedHistory().entries.first else { return }
        PinnedWindowController.pin(fileURL: url)
    }

    @objc private func revealRecent(_ sender: NSMenuItem) {
        guard let url = sender.representedObject as? URL else { return }
        NSWorkspace.shared.activateFileViewerSelecting([url])
    }
}
