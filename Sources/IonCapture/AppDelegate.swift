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
}

/// Composition root: builds and owns every long-lived object.
@MainActor
final class AppContainer: NSObject {

    private let settingsModel: SettingsModel
    private let historyStore: HistoryStore
    private let quickAccess: QuickAccessPanelController
    private let router: PostCaptureRouter
    private let coordinator: CaptureCoordinator
    private var hotkeys: HotkeyManager?
    private var statusItem: StatusItemController?
    private var preferencesWindow: PreferencesWindowController?

    override init() {
        let settingsModel = SettingsModel(store: UserDefaultsSettingsStore())
        self.settingsModel = settingsModel
        self.historyStore = HistoryStore()
        self.quickAccess = QuickAccessPanelController(
            defaultSaveDirectory: { settingsModel.settings.resolvedSaveDirectory })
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
        let preferencesWindow = PreferencesWindowController(model: settingsModel)
        self.preferencesWindow = preferencesWindow
        self.statusItem = StatusItemController(
            coordinator: coordinator,
            historyStore: historyStore,
            openPreferences: { preferencesWindow.show() })
        self.hotkeys = HotkeyManager(coordinator: coordinator)
        configureNotifications()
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
        if let path = userInfo["path"] as? String {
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
