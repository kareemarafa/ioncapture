import AppKit
import IonCaptureCore
import ServiceManagement

/// Observable bridge between the SwiftUI preferences UI and the immutable
/// Core settings. Every change replaces the snapshot and persists it.
@MainActor
@Observable
final class SettingsModel {

    private(set) var settings: AppSettings
    private let store: SettingsStore

    init(store: SettingsStore) {
        self.store = store
        self.settings = store.load()
    }

    func update(_ mutate: (inout AppSettings) -> Void) {
        settings = settings.with(mutate)
        do {
            try store.save(settings)
        } catch {
            let alert = NSAlert()
            alert.messageText = "Could not save preferences"
            alert.informativeText = error.localizedDescription
            alert.runModal()
        }
    }

    // MARK: - Launch at login (SMAppService needs a real app bundle)

    var isLaunchAtLoginAvailable: Bool {
        Bundle.main.bundleIdentifier != nil
    }

    var launchAtLogin: Bool {
        guard isLaunchAtLoginAvailable else { return false }
        return SMAppService.mainApp.status == .enabled
    }

    func setLaunchAtLogin(_ enabled: Bool) {
        guard isLaunchAtLoginAvailable else { return }
        do {
            if enabled {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
        } catch {
            let alert = NSAlert()
            alert.messageText = "Could not update Login Item"
            alert.informativeText = error.localizedDescription
            alert.runModal()
        }
    }
}
