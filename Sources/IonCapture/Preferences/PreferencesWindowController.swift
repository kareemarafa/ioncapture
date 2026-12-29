import AppKit
import SwiftUI

/// Hosts the SwiftUI preferences UI in a standard titled window.
@MainActor
final class PreferencesWindowController {

    private var window: NSWindow?
    private let model: SettingsModel
    private let updates: UpdateController

    init(model: SettingsModel, updates: UpdateController) {
        self.model = model
        self.updates = updates
    }

    func show() {
        let window = self.window ?? makeWindow()
        self.window = window
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
    }

    private func makeWindow() -> NSWindow {
        let window = NSWindow(
            contentRect: NSRect(origin: .zero, size: PreferencesView.size),
            styleMask: [.titled, .closable, .miniaturizable, .fullSizeContentView],
            backing: .buffered,
            defer: false)
        window.title = "IonCapture Preferences"
        // The sidebar runs up behind the window buttons, and each section
        // shows its own title.
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        // An empty toolbar centers the window buttons on the section title.
        window.toolbar = NSToolbar()
        window.toolbarStyle = .unified
        window.isReleasedWhenClosed = false
        let content = NSHostingView(rootView: PreferencesView(
            model: model, updates: updates))
        // The view lays out its own title bar area.
        content.safeAreaRegions = []
        window.contentView = content
        window.center()
        return window
    }
}
