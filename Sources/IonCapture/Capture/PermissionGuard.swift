import AppKit
import ScreenCaptureKit

/// Screen Recording (TCC) permission handling.
/// Flow ported from Snapzy's ScreenCaptureManager (BSD-3, see THIRD_PARTY_LICENSES.md):
/// preflight -> SCShareableContent probe (triggers the native dialog) ->
/// CGRequestScreenCaptureAccess -> deep-link to System Settings.
@MainActor
final class PermissionGuard {

    var isGranted: Bool { CGPreflightScreenCaptureAccess() }

    /// Ensures permission, prompting if needed. Returns false when the user
    /// must grant access in System Settings (and we've sent them there).
    func ensurePermission() async -> Bool {
        if CGPreflightScreenCaptureAccess() { return true }

        do {
            _ = try await SCShareableContent.current
            return true
        } catch {
            let granted = CGRequestScreenCaptureAccess()
            if !granted {
                showExplanationAndOpenSettings()
            }
            return CGPreflightScreenCaptureAccess()
        }
    }

    private func showExplanationAndOpenSettings() {
        let alert = NSAlert()
        alert.messageText = "Screen Recording permission needed"
        alert.informativeText = """
        IonCapture needs Screen Recording access to take screenshots. \
        Enable it for IonCapture in System Settings → Privacy & Security → \
        Screen & System Audio Recording, then relaunch the app.
        """
        alert.addButton(withTitle: "Open System Settings")
        alert.addButton(withTitle: "Later")
        NSApp.activate(ignoringOtherApps: true)
        if alert.runModal() == .alertFirstButtonReturn {
            openScreenRecordingSettings()
        }
    }

    func openScreenRecordingSettings() {
        let pane = "x-apple.systempreferences:com.apple.preference.security"
            + "?Privacy_ScreenCapture"
        guard let url = URL(string: pane) else { return }
        NSWorkspace.shared.open(url)
    }
}
