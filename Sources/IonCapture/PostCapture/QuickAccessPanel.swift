import AppKit
import IonCaptureCore
import SwiftUI

/// CleanShot-style Quick Access Overlay: a floating thumbnail in the
/// bottom-left corner after each capture. No editor — just drag-out,
/// Copy, Save/Reveal and Close. Panel setup ported from better-shot's
/// PreviewOverlay (BSD-3, see THIRD_PARTY_LICENSES.md).
@MainActor
@Observable
final class QuickAccessPanelController: NSObject {

    private(set) var currentURL: URL?
    private(set) var savedToDisk = false

    private var panel: NSPanel?
    private var dismissTask: Task<Void, Never>?
    private var screenFollowTask: Task<Void, Never>?
    private var autoDismissDelay: Double = 0
    private var isDraggingOut = false
    private var defaultSaveDirectory: () -> URL
    private let openEditor: (URL) -> Void

    private let panelSize = NSSize(width: 224, height: 190)

    init(
        defaultSaveDirectory: @escaping () -> URL,
        openEditor: @escaping (URL) -> Void
    ) {
        self.defaultSaveDirectory = defaultSaveDirectory
        self.openEditor = openEditor
        super.init()
    }

    /// Clicking the thumbnail (or the pencil button) opens the editor.
    func editCurrent() {
        guard let url = currentURL else { return }
        dismiss()
        openEditor(url)
    }

    func show(fileURL: URL, savedToDisk: Bool, dismissAfter seconds: Double) {
        dismissTask?.cancel()
        currentURL = fileURL
        self.savedToDisk = savedToDisk
        self.autoDismissDelay = seconds

        if panel == nil {
            createPanel()
        }
        positionPanel()
        panel?.orderFrontRegardless()
        scheduleAutoDismiss()
        startFollowingActiveScreen()
    }

    private func scheduleAutoDismiss() {
        dismissTask?.cancel()
        guard autoDismissDelay > 0 else { return }
        dismissTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(self?.autoDismissDelay ?? 0))
            guard !Task.isCancelled else { return }
            self?.dismiss()
        }
    }

    func dismiss() {
        dismissTask?.cancel()
        dismissTask = nil
        screenFollowTask?.cancel()
        screenFollowTask = nil
        isDraggingOut = false
        panel?.orderOut(nil)
        panel = nil
        currentURL = nil
    }

    // MARK: - Drag session bookkeeping

    func dragDidStart() {
        isDraggingOut = true
        pauseAutoDismiss()
    }

    func dragDidEnd(dropped: Bool) {
        isDraggingOut = false
        if dropped {
            dismiss()
        } else {
            resumeAutoDismiss()
        }
    }

    // MARK: - Context menu (mirrors the native screenshot thumbnail's menu)

    func showContextMenu(for view: NSView, with event: NSEvent) {
        guard currentURL != nil else { return }
        pauseAutoDismiss()

        let menu = NSMenu()
        func add(_ title: String, _ action: Selector) {
            let item = NSMenuItem(title: title, action: action, keyEquivalent: "")
            item.target = self
            menu.addItem(item)
        }

        add("Save to Desktop", #selector(menuSaveToDesktop))
        add("Save to Documents", #selector(menuSaveToDocuments))
        add("Save to Clipboard", #selector(menuSaveToClipboard))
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
        add("Annotate", #selector(menuAnnotate))
        add("Close", #selector(menuClose))

        // Runs the menu tracking loop synchronously.
        NSMenu.popUpContextMenu(menu, with: event, for: view)
        resumeAutoDismiss()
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
        copyToClipboard()
    }

    @objc private func menuOpenIn(_ sender: NSMenuItem) {
        guard
            let url = currentURL,
            let bundleID = sender.representedObject as? String,
            let appURL = NSWorkspace.shared.urlForApplication(
                withBundleIdentifier: bundleID)
        else { return }
        NSWorkspace.shared.open(
            [url], withApplicationAt: appURL,
            configuration: NSWorkspace.OpenConfiguration())
        dismiss()
    }

    @objc private func menuShowInFinder() {
        guard let url = currentURL else { return }
        NSWorkspace.shared.activateFileViewerSelecting([url])
        dismiss()
    }

    @objc private func menuDelete() {
        guard let url = currentURL else { return }
        do {
            try FileManager.default.trashItem(at: url, resultingItemURL: nil)
            dismiss()
        } catch {
            presentError("Could not delete screenshot", error)
        }
    }

    @objc private func menuAnnotate() {
        editCurrent()
    }

    @objc private func menuClose() {
        dismiss()
    }

    private func saveCopy(to directory: URL?) {
        guard let url = currentURL, let directory else { return }
        let destination = FilenameTemplate.uniqueURL(
            directory: directory,
            baseName: url.deletingPathExtension().lastPathComponent,
            fileExtension: url.pathExtension,
            fileExists: { FileManager.default.fileExists(atPath: $0.path) })
        do {
            try FileManager.default.copyItem(at: url, to: destination)
            try? FileManager.default.setAttributes(
                [.posixPermissions: 0o600], ofItemAtPath: destination.path)
            dismiss()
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

    // MARK: - Multi-display: follow the active screen

    /// While visible, the thumbnail relocates to whichever screen the user is
    /// working on (the one containing the pointer), so it is never stranded
    /// on another display. Never moves mid-hover (same screen by definition)
    /// or mid-drag.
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

        let frame = activeScreen.visibleFrame
        let target = NSRect(
            origin: NSPoint(x: frame.minX + 12, y: frame.minY + 12),
            size: panelSize)
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.25
            context.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            panel.animator().setFrame(target, display: true)
        }
    }

    /// Called on hover-in so the panel doesn't vanish mid-interaction.
    func pauseAutoDismiss() {
        dismissTask?.cancel()
        dismissTask = nil
    }

    /// Called on hover-out: the countdown restarts from the full delay, so the
    /// user-configured auto-dismiss still happens after an incidental hover.
    func resumeAutoDismiss() {
        scheduleAutoDismiss()
    }

    // MARK: - Actions

    func copyToClipboard() {
        guard let url = currentURL else { return }
        PasteboardWriter.copy(contentsOf: url)
        dismiss()
    }

    func saveOrReveal() {
        guard let url = currentURL else { return }
        if savedToDisk {
            NSWorkspace.shared.activateFileViewerSelecting([url])
            dismiss()
        } else {
            presentSavePanel(for: url)
        }
    }

    private func presentSavePanel(for temporaryURL: URL) {
        let savePanel = NSSavePanel()
        savePanel.directoryURL = defaultSaveDirectory()
        savePanel.nameFieldStringValue = temporaryURL.lastPathComponent
        NSApp.activate(ignoringOtherApps: true)
        savePanel.begin { [weak self] response in
            guard response == .OK, let destination = savePanel.url else { return }
            do {
                if FileManager.default.fileExists(atPath: destination.path) {
                    try FileManager.default.removeItem(at: destination)
                }
                try FileManager.default.copyItem(at: temporaryURL, to: destination)
                Task { @MainActor [weak self] in self?.dismiss() }
            } catch {
                Task { @MainActor in
                    let alert = NSAlert()
                    alert.messageText = "Could not save screenshot"
                    alert.informativeText = error.localizedDescription
                    alert.runModal()
                }
            }
        }
    }

    // MARK: - Panel

    private func createPanel() {
        let panel = NSPanel(
            contentRect: NSRect(origin: .zero, size: panelSize),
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
            rootView: QuickAccessCardView(controller: self))
        self.panel = panel
    }

    private func positionPanel() {
        let mouse = NSEvent.mouseLocation
        let screen = NSScreen.screens.first { $0.frame.contains(mouse) }
            ?? NSScreen.main
        guard let panel, let screen else { return }
        let frame = screen.visibleFrame
        panel.setFrame(
            NSRect(
                origin: NSPoint(x: frame.minX + 12, y: frame.minY + 12),
                size: panelSize),
            display: true)
    }
}

// MARK: - Card view

struct QuickAccessCardView: View {
    let controller: QuickAccessPanelController
    @State private var isHovered = false
    @State private var thumbnail: NSImage?

    private let cardSize = CGSize(width: 176, height: 132)

    var body: some View {
        Group {
            if let image = thumbnail {
                ZStack {
                    Image(nsImage: image)
                        .resizable()
                        .aspectRatio(contentMode: .fit)
                        .frame(maxWidth: cardSize.width, maxHeight: cardSize.height)
                    FileDragView(
                        fileURL: controller.currentURL,
                        preview: image,
                        onDragStarted: { controller.dragDidStart() },
                        onDragEnded: { dropped in
                            controller.dragDidEnd(dropped: dropped)
                        },
                        onClick: { controller.editCurrent() },
                        onRightClick: { view, event in
                            controller.showContextMenu(for: view, with: event)
                        })
                    if isHovered {
                        actionOverlay
                            .transition(.opacity.animation(.easeInOut(duration: 0.15)))
                    }
                }
                .frame(width: cardSize.width, height: cardSize.height)
                .background(.black.opacity(0.2))
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .strokeBorder(.white.opacity(0.25), lineWidth: 0.5))
                .shadow(color: .black.opacity(0.35), radius: 14, y: 6)
                .onHover { hovering in
                    withAnimation(.easeInOut(duration: 0.15)) { isHovered = hovering }
                    if hovering {
                        controller.pauseAutoDismiss()
                    } else {
                        controller.resumeAutoDismiss()
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
        .padding(.leading, 16)
        .padding(.bottom, 16)
        .onChange(of: controller.currentURL) { _, newURL in
            loadThumbnail(from: newURL)
        }
        .onAppear { loadThumbnail(from: controller.currentURL) }
    }

    private var actionOverlay: some View {
        ZStack {
            // Scrim must not intercept events: drags start on the AppKit
            // drag view beneath it; only the buttons stay clickable.
            Color.black.opacity(0.45)
                .allowsHitTesting(false)
            VStack {
                HStack {
                    iconButton("pencil.circle.fill") { controller.editCurrent() }
                    Spacer()
                    iconButton("xmark.circle.fill") { controller.dismiss() }
                }
                Spacer()
                HStack(spacing: 8) {
                    pillButton("Copy") { controller.copyToClipboard() }
                    pillButton(controller.savedToDisk ? "Reveal" : "Save…") {
                        controller.saveOrReveal()
                    }
                }
            }
            .padding(8)
        }
    }

    private func loadThumbnail(from url: URL?) {
        guard let url else {
            thumbnail = nil
            return
        }
        thumbnail = NSImage(contentsOf: url)
    }

    private func iconButton(
        _ systemName: String, action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Image(systemName: systemName)
                .symbolRenderingMode(.palette)
                .foregroundStyle(.white, .white.opacity(0.25))
                .font(.system(size: 17))
        }
        .buttonStyle(.plain)
    }

    private func pillButton(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(.black.opacity(0.85))
                .padding(.horizontal, 10)
                .padding(.vertical, 4)
                .background(.white.opacity(0.9), in: Capsule())
        }
        .buttonStyle(.plain)
    }
}
