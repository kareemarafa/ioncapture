import AppKit
import SwiftUI

/// Hosts the SwiftUI preferences UI in a standard titled window.
@MainActor
final class PreferencesWindowController {

    private var window: NSWindow?
    private let model: SettingsModel

    init(model: SettingsModel) {
        self.model = model
    }

    func show() {
        if window == nil {
            let window = NSWindow(
                contentRect: NSRect(x: 0, y: 0, width: 480, height: 420),
                styleMask: [.titled, .closable, .miniaturizable],
                backing: .buffered,
                defer: false)
            window.title = "IonCapture Preferences"
            window.isReleasedWhenClosed = false
            window.contentView = NSHostingView(
                rootView: PreferencesView(model: model))
            window.center()
            self.window = window
        }
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
    }
}
