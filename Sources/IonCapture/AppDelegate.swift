import AppKit
import IonCaptureCore
import UserNotifications

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {

    private var container: AppContainer?

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        let container = AppContainer()
        self.container = container
        container.start()
    }

    func applicationSupportsSecureRestorableState(_ app: NSApplication) -> Bool {
        true
    }

    func applicationShouldTerminate(
        _ sender: NSApplication
    ) -> NSApplication.TerminateReply {
        container?.confirmsQuit() == false ? .terminateCancel : .terminateNow
    }

    func applicationWillTerminate(_ notification: Notification) {
        TemporaryCaptureCleaner.removeAll()
    }
}

/// Clipboard-only captures land in a private temp folder; screenshots are
/// sensitive, so they must not accumulate there indefinitely.
@MainActor
enum TemporaryCaptureCleaner {

    static var directory: URL {
        FileManager.default.temporaryDirectory
            .appendingPathComponent("IonCapture", isDirectory: true)
    }

    /// On quit: drop the whole folder.
    static func removeAll() {
        try? FileManager.default.removeItem(at: directory)
    }

    /// Sweeps temp captures older than an hour, so clipboard-only usage
    /// cannot grow unbounded. Runs at launch and after every capture.
    /// `excluding` protects the file a visible thumbnail still references —
    /// with auto-dismiss off it can legitimately outlive the age limit.
    static func sweepStale(
        olderThan age: TimeInterval = 60 * 60, excluding: [URL] = []
    ) {
        guard let files = try? FileManager.default.contentsOfDirectory(
            at: directory, includingPropertiesForKeys: [.contentModificationDateKey])
        else { return }
        let cutoff = Date().addingTimeInterval(-age)
        let excludedPaths = Set(excluding.map(\.path))
        for file in files {
            if excludedPaths.contains(file.path) { continue }
            let modified = (try? file.resourceValues(
                forKeys: [.contentModificationDateKey]))?.contentModificationDate
            if let modified, modified < cutoff {
                try? FileManager.default.removeItem(at: file)
            }
        }
    }
}

/// Composition root: builds and owns every long-lived object.
@MainActor
final class AppContainer: NSObject {

    private let settingsModel: SettingsModel
    private let historyStore: HistoryStore
    private let quickAccess: QuickAccessPanelController
    private let router: PostCaptureRouter
    private let coordinator: CaptureCoordinator
    private let updates = UpdateController()
    private var hotkeys: HotkeyManager?
    private var statusItem: StatusItemController?
    private var preferencesWindow: PreferencesWindowController?

    override init() {
        let settingsModel = SettingsModel(store: UserDefaultsSettingsStore())
        self.settingsModel = settingsModel
        let historyStore = HistoryStore()
        self.historyStore = historyStore
        self.quickAccess = QuickAccessPanelController(
            defaultSaveDirectory: { settingsModel.settings.resolvedSaveDirectory },
            openEditor: { url in EditorWindowController.open(fileURL: url) },
            onSaved: { url in historyStore.recordCapture(at: url) })
        self.router = PostCaptureRouter(
            settingsProvider: { settingsModel.settings },
            historyStore: historyStore,
            quickAccess: quickAccess)
        self.coordinator = CaptureCoordinator(
            engine: CaptureEngine(),
            overlay: SelectionOverlayController(),
            permissionGuard: PermissionGuard(),
            router: router,
            historyStore: historyStore,
            settingsProvider: { settingsModel.settings })
        super.init()
    }

    func start() {
        let preferencesWindow = PreferencesWindowController(
            model: settingsModel, updates: updates)
        self.preferencesWindow = preferencesWindow
        self.statusItem = StatusItemController(
            coordinator: coordinator,
            historyStore: historyStore,
            updates: updates,
            openPreferences: { preferencesWindow.show() })
        self.hotkeys = HotkeyManager(coordinator: coordinator)
        configureNotifications()
        TemporaryCaptureCleaner.sweepStale()
        updates.start()

        // Closing the editor returns to the draggable thumbnail.
        let quickAccess = self.quickAccess
        let settingsModel = self.settingsModel
        EditorWindowController.onFinished = { url in
            let settings = settingsModel.settings
            let isTemporary = url.path.hasPrefix(
                TemporaryCaptureCleaner.directory.path)
            quickAccess.show(
                fileURL: url,
                savedToDisk: !isTemporary,
                dismissAfter: settings.autoDismissOverlay
                    ? settings.overlayDismissSeconds : 0)
        }
    }

    // MARK: - Quitting

    /// Asks before an update discards unsaved work. Quitting by hand has never
    /// asked, and still doesn't.
    func confirmsQuit() -> Bool {
        guard updates.isRelaunching else { return true }
        EditorWindowController.commitPendingText()
        guard let warning = unsavedWork().warning else { return true }
        let alert = NSAlert()
        alert.messageText = "Update IonCapture now?"
        alert.informativeText = warning
            + " To keep it, cancel and save first. The update stays ready."
        alert.addButton(withTitle: "Cancel")
        alert.addButton(withTitle: "Update Anyway")
        NSApp.activate(ignoringOtherApps: true)
        return alert.runModal() == .alertSecondButtonReturn
    }

    private func unsavedWork() -> UnsavedWork {
        let temporaryFolder = TemporaryCaptureCleaner.directory.path
        let openTemporaryFiles = (PinnedWindowController.currentURLs
            + EditorWindowController.currentURLs)
            .filter { $0.path.hasPrefix(temporaryFolder) }
        return UnsavedWork(
            captures: Set(quickAccess.unsavedURLs + openTemporaryFiles).count,
            editors: EditorWindowController.unsavedCount)
    }

    // MARK: - Notifications (clicking one reveals the file)

    private func configureNotifications() {
        guard Bundle.main.bundleIdentifier != nil else { return }
        let center = UNUserNotificationCenter.current()
        center.delegate = self
        center.requestAuthorization(options: [.alert, .sound]) { _, _ in }
    }
}

extension AppContainer: UNUserNotificationCenterDelegate {

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse,
        withCompletionHandler completionHandler: @escaping () -> Void
    ) {
        let userInfo = response.notification.request.content.userInfo
        if UpdateNotification.matches(response) {
            Task { @MainActor in self.updates.performMenuAction() }
        } else if let path = userInfo["path"] as? String {
            let url = URL(fileURLWithPath: path)
            Task { @MainActor in
                NSWorkspace.shared.activateFileViewerSelecting([url])
            }
        }
        completionHandler()
    }

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification,
        withCompletionHandler completionHandler:
            @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        completionHandler([.banner, .sound])
    }
}
