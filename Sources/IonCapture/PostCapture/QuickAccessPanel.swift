import AppKit
import IonCaptureCore
import SwiftUI

/// One capture in the thumbnail stack.
struct ThumbnailEntry: Identifiable, Equatable {
    let id: UUID
    let url: URL
    let savedToDisk: Bool
    let autoDismissDelay: Double

    init(url: URL, savedToDisk: Bool, autoDismissDelay: Double) {
        self.id = UUID()
        self.url = url
        self.savedToDisk = savedToDisk
        self.autoDismissDelay = autoDismissDelay
    }
}

/// CleanShot-style Quick Access Overlay: captures stack vertically in the
/// bottom-left corner (newest at the bottom), each card independently
/// draggable, editable and dismissible. Panel setup ported from better-shot's
/// PreviewOverlay (BSD-3, see THIRD_PARTY_LICENSES.md).
@MainActor
@Observable
final class QuickAccessPanelController: NSObject {

    private(set) var entries: [ThumbnailEntry] = []  // newest first

    private var panel: NSPanel?
    private var dismissTasks: [UUID: Task<Void, Never>] = [:]
    private var screenFollowTask: Task<Void, Never>?
    private var isDraggingOut = false
    private var defaultSaveDirectory: () -> URL
    private let openEditor: (URL) -> Void
    /// Called with the destination after any explicit save (records history).
    private let onSaved: (URL) -> Void

    static let cardSize = CGSize(width: 176, height: 132)
    private let cardSpacing: CGFloat = 10
    private let edgePadding: CGFloat = 16
    private let panelWidth: CGFloat = 224
    /// Oldest cards drop off past this depth so the stack stays manageable.
    private let maxStackDepth = 5

    var currentURLs: [URL] { entries.map(\.url) }
    var unsavedURLs: [URL] { entries.filter { !$0.savedToDisk }.map(\.url) }

    init(
        defaultSaveDirectory: @escaping () -> URL,
        openEditor: @escaping (URL) -> Void,
        onSaved: @escaping (URL) -> Void
    ) {
        self.defaultSaveDirectory = defaultSaveDirectory
        self.openEditor = openEditor
        self.onSaved = onSaved
        super.init()
    }

    // MARK: - Stack management

    func show(fileURL: URL, savedToDisk: Bool, dismissAfter seconds: Double) {
        // Re-showing the same file (e.g. returning from the editor) replaces
        // its card rather than duplicating it.
        if let existing = entries.first(where: { $0.url == fileURL }) {
            removeEntry(existing.id, closePanelIfEmpty: false)
        }
        let entry = ThumbnailEntry(
            url: fileURL, savedToDisk: savedToDisk, autoDismissDelay: seconds)
        entries.insert(entry, at: 0)
        while entries.count > maxStackDepth {
            let dropped = entries.removeLast()
            dismissTasks[dropped.id]?.cancel()
            dismissTasks[dropped.id] = nil
        }

        ensurePanel()
        layoutPanel()
        panel?.orderFrontRegardless()
        scheduleAutoDismiss(for: entry)
        startFollowingActiveScreen()
    }

    func dismiss(_ id: UUID) {
        removeEntry(id, closePanelIfEmpty: true)
    }

    func dismissAll() {
        for task in dismissTasks.values { task.cancel() }
        dismissTasks = [:]
        entries = []
        closePanel()
    }

    private func removeEntry(_ id: UUID, closePanelIfEmpty: Bool) {
        dismissTasks[id]?.cancel()
        dismissTasks[id] = nil
        entries.removeAll { $0.id == id }
        if entries.isEmpty {
            if closePanelIfEmpty { closePanel() }
        } else {
            layoutPanel()
        }
    }

    private func closePanel() {
        screenFollowTask?.cancel()
        screenFollowTask = nil
        isDraggingOut = false
        panel?.orderOut(nil)
        panel = nil
    }

    // MARK: - Auto-dismiss (per card)

    private func scheduleAutoDismiss(for entry: ThumbnailEntry) {
        dismissTasks[entry.id]?.cancel()
        guard entry.autoDismissDelay > 0 else { return }
        dismissTasks[entry.id] = Task { [weak self] in
            try? await Task.sleep(for: .seconds(entry.autoDismissDelay))
            guard !Task.isCancelled else { return }
            self?.dismiss(entry.id)
        }
    }

    func pauseAutoDismiss(for entry: ThumbnailEntry) {
        dismissTasks[entry.id]?.cancel()
        dismissTasks[entry.id] = nil
    }

    func resumeAutoDismiss(for entry: ThumbnailEntry) {
        guard entries.contains(entry) else { return }
        scheduleAutoDismiss(for: entry)
    }

    // MARK: - Per-card actions

    func dragDidStart(_ entry: ThumbnailEntry) {
        isDraggingOut = true
        pauseAutoDismiss(for: entry)
    }

    func dragDidEnd(_ entry: ThumbnailEntry, dropped: Bool) {
        isDraggingOut = false
        if dropped {
            dismiss(entry.id)
        } else {
            resumeAutoDismiss(for: entry)
        }
    }

    func editEntry(_ entry: ThumbnailEntry) {
        dismiss(entry.id)
        openEditor(entry.url)
    }

    func copyToClipboard(_ entry: ThumbnailEntry) {
        PasteboardWriter.copy(contentsOf: entry.url)
        dismiss(entry.id)
    }

    func saveOrReveal(_ entry: ThumbnailEntry) {
        if entry.savedToDisk {
            NSWorkspace.shared.activateFileViewerSelecting([entry.url])
            dismiss(entry.id)
        } else {
            saveToDefaultDirectory(entry)
        }
    }

    /// One-press save: copies the temp capture into the configured save
    /// folder (unique name, owner-only) and drops the temp original.
    private func saveToDefaultDirectory(_ entry: ThumbnailEntry) {
        do {
            let destination = try CaptureFileSaver.saveCopy(
                of: entry.url, to: defaultSaveDirectory())
            removeTemporaryOriginal(of: entry)
            onSaved(destination)
            dismiss(entry.id)
        } catch {
            presentError("Could not save screenshot", error)
        }
    }

    /// After an explicit save, an unsaved entry's temp original is obsolete.
    /// Never touches files outside the app's temp folder — for an already
    /// saved entry, `url` is the user's file.
    private func removeTemporaryOriginal(of entry: ThumbnailEntry) {
        guard entry.url.path.hasPrefix(
            TemporaryCaptureCleaner.directory.path) else { return }
        try? FileManager.default.removeItem(at: entry.url)
    }

    private func presentSavePanel(for entry: ThumbnailEntry) {
        let savePanel = NSSavePanel()
        savePanel.directoryURL = defaultSaveDirectory()
        savePanel.nameFieldStringValue = entry.url.lastPathComponent
        NSApp.activate(ignoringOtherApps: true)
        savePanel.begin { [weak self] response in
            guard response == .OK, let destination = savePanel.url else { return }
            MainActor.assumeIsolated {
                do {
                    if FileManager.default.fileExists(atPath: destination.path) {
                        try FileManager.default.removeItem(at: destination)
                    }
                    try FileManager.default.copyItem(at: entry.url, to: destination)
                    self?.removeTemporaryOriginal(of: entry)
                    self?.onSaved(destination)
                    self?.dismiss(entry.id)
                } catch {
                    self?.presentError("Could not save screenshot", error)
                }
            }
        }
    }

    // MARK: - Context menu (mirrors the native screenshot thumbnail's menu)

    private var menuEntry: ThumbnailEntry?

    func showContextMenu(
        for view: NSView, with event: NSEvent, entry: ThumbnailEntry
    ) {
        menuEntry = entry
        pauseAutoDismiss(for: entry)

        let menu = NSMenu()
        func add(_ title: String, _ action: Selector) {
            let item = NSMenuItem(title: title, action: action, keyEquivalent: "")
            item.target = self
            menu.addItem(item)
        }

        add("Save to Desktop", #selector(menuSaveToDesktop))
        add("Save to Documents", #selector(menuSaveToDocuments))
        add("Save to Clipboard", #selector(menuSaveToClipboard))
        add("Save As…", #selector(menuSaveAs))
        menu.addItem(.separator())

        let openTargets = [
            ("Open in Mail", "com.apple.mail"),
            ("Open in Preview", "com.apple.Preview"),
            ("Open in Photos", "com.apple.Photos"),
        ]
        for (title, bundleID) in openTargets
        where NSWorkspace.shared.urlForApplication(
            withBundleIdentifier: bundleID) != nil {
            let item = NSMenuItem(
                title: title, action: #selector(menuOpenIn(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = bundleID
            menu.addItem(item)
        }
        menu.addItem(.separator())

        add("Show in Finder", #selector(menuShowInFinder))
        add("Delete", #selector(menuDelete))
        menu.addItem(.separator())
        add("Pin to Screen", #selector(menuPin))
        add("Annotate", #selector(menuAnnotate))
        add("Close", #selector(menuClose))

        // Runs the menu tracking loop synchronously.
        NSMenu.popUpContextMenu(menu, with: event, for: view)
        resumeAutoDismiss(for: entry)
        menuEntry = nil
    }

    @objc private func menuSaveToDesktop() {
        saveCopy(to: FileManager.default.urls(
            for: .desktopDirectory, in: .userDomainMask).first)
    }

    @objc private func menuSaveToDocuments() {
        saveCopy(to: FileManager.default.urls(
            for: .documentDirectory, in: .userDomainMask).first)
    }

    @objc private func menuSaveToClipboard() {
        guard let entry = menuEntry else { return }
        copyToClipboard(entry)
    }

    @objc private func menuSaveAs() {
        guard let entry = menuEntry else { return }
        presentSavePanel(for: entry)
    }

    @objc private func menuOpenIn(_ sender: NSMenuItem) {
        guard
            let entry = menuEntry,
            let bundleID = sender.representedObject as? String,
            let appURL = NSWorkspace.shared.urlForApplication(
                withBundleIdentifier: bundleID)
        else { return }
        NSWorkspace.shared.open(
            [entry.url], withApplicationAt: appURL,
            configuration: NSWorkspace.OpenConfiguration())
        dismiss(entry.id)
    }

    @objc private func menuShowInFinder() {
        guard let entry = menuEntry else { return }
        NSWorkspace.shared.activateFileViewerSelecting([entry.url])
        dismiss(entry.id)
    }

    @objc private func menuDelete() {
        guard let entry = menuEntry else { return }
        do {
            try FileManager.default.trashItem(at: entry.url, resultingItemURL: nil)
            dismiss(entry.id)
        } catch {
            presentError("Could not delete screenshot", error)
        }
    }

    @objc private func menuPin() {
        guard let entry = menuEntry else { return }
        PinnedWindowController.pin(fileURL: entry.url)
        dismiss(entry.id)
    }

    @objc private func menuAnnotate() {
        guard let entry = menuEntry else { return }
        editEntry(entry)
    }

    @objc private func menuClose() {
        guard let entry = menuEntry else { return }
        dismiss(entry.id)
    }

    private func saveCopy(to directory: URL?) {
        guard let entry = menuEntry, let directory else { return }
        do {
            let destination = try CaptureFileSaver.saveCopy(
                of: entry.url, to: directory)
            removeTemporaryOriginal(of: entry)
            onSaved(destination)
            dismiss(entry.id)
        } catch {
            presentError("Could not save screenshot", error)
        }
    }

    private func presentError(_ title: String, _ error: Error) {
        let alert = NSAlert()
        alert.messageText = title
        alert.informativeText = error.localizedDescription
        NSApp.activate(ignoringOtherApps: true)
        alert.runModal()
    }

    // MARK: - Panel

    private func ensurePanel() {
        guard panel == nil else { return }
        let panel = NSPanel(
            contentRect: NSRect(origin: .zero, size: CGSize(width: panelWidth, height: 190)),
            styleMask: [.borderless, .nonactivatingPanel, .fullSizeContentView],
            backing: .buffered,
            defer: false)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.level = .floating
        panel.hidesOnDeactivate = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.contentView = NSHostingView(
            rootView: QuickAccessStackView(controller: self))
        panel.setFrame(panelFrame(on: screenUnderMouse()), display: false)
        self.panel = panel
    }

    /// Bottom-left corner of the given screen, tall enough for the stack.
    private func panelFrame(on screen: NSScreen) -> NSRect {
        let count = CGFloat(max(1, entries.count))
        let height = edgePadding + 8
            + count * Self.cardSize.height
            + (count - 1) * cardSpacing
        let frame = screen.visibleFrame
        return NSRect(
            x: frame.minX + 12, y: frame.minY + 12,
            width: panelWidth, height: height)
    }

    private func layoutPanel() {
        guard let panel else { return }
        let screen = panel.screen ?? screenUnderMouse()
        panel.setFrame(panelFrame(on: screen), display: true)
    }

    private func screenUnderMouse() -> NSScreen {
        let mouse = NSEvent.mouseLocation
        return NSScreen.screens.first { $0.frame.contains(mouse) }
            ?? NSScreen.main
            ?? NSScreen.screens[0]
    }

    // MARK: - Multi-display: follow the active screen

    /// While visible, the stack relocates to whichever screen the user is
    /// working on. Never moves mid-hover (same screen by definition) or
    /// mid-drag.
    private func startFollowingActiveScreen() {
        screenFollowTask?.cancel()
        screenFollowTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(500))
                guard !Task.isCancelled else { return }
                self?.followActiveScreenIfNeeded()
            }
        }
    }

    private func followActiveScreenIfNeeded() {
        guard let panel, panel.isVisible, !isDraggingOut else { return }
        let mouse = NSEvent.mouseLocation
        guard
            let activeScreen = NSScreen.screens.first(where: {
                $0.frame.contains(mouse)
            }),
            activeScreen.displayID != panel.screen?.displayID
        else {
            return
        }

        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.25
            context.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            panel.animator().setFrame(
                panelFrame(on: activeScreen), display: true)
        }
    }
}
