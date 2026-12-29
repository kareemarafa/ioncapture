import AppKit
import Combine
import IonCaptureCore
import OSLog
import Sparkle

/// Owns the Sparkle updater, the app's only network client.
///
/// Nothing is contacted until the user agrees to automatic checks (Sparkle
/// asks on the second launch) or picks "Check for Updates…". Sparkle persists
/// the two preferences itself, so they are mirrored here, not in AppSettings.
@MainActor
@Observable
final class UpdateController: NSObject {

    private(set) var status: UpdateStatus = .idle
    private(set) var checksAutomatically = false
    private(set) var installsAutomatically = false
    /// True once an update has started quitting the app. Stays true if the user
    /// cancels that: Sparkle announces only the first attempt, not a retry.
    @ObservationIgnored private(set) var isRelaunching = false

    @ObservationIgnored private var sparkle: SPUStandardUpdaterController?
    @ObservationIgnored private var installAndRelaunch: (() -> Void)?
    @ObservationIgnored private var observations: Set<AnyCancellable> = []
    @ObservationIgnored private let logger = Logger(
        subsystem: "com.kareema.ioncapture", category: "updates")

    /// False for unbundled runs and builds without an update signing key.
    var isAvailable: Bool { sparkle != nil }

    func start(bundle: Bundle = .main) {
        guard sparkle == nil,
              UpdateConfiguration.isComplete(in: bundle.infoDictionary ?? [:])
        else { return }

        let controller = SPUStandardUpdaterController(
            startingUpdater: false, updaterDelegate: self, userDriverDelegate: self)
        do {
            // Started by hand: the automatic start shows an alert on failure.
            try controller.updater.start()
        } catch {
            logger.error("Updater did not start: \(error.localizedDescription, privacy: .public)")
            return
        }
        sparkle = controller
        mirrorPreferences(of: controller.updater)
    }

    /// The menu item's action, whatever the current status.
    func performMenuAction() {
        if case .readyToInstall = status, let installAndRelaunch {
            installAndRelaunch()
        } else {
            // Also brings an update that is already waiting into focus.
            sparkle?.checkForUpdates(nil)
        }
    }

    func setChecksAutomatically(_ enabled: Bool) {
        sparkle?.updater.automaticallyChecksForUpdates = enabled
    }

    func setInstallsAutomatically(_ enabled: Bool) {
        sparkle?.updater.automaticallyDownloadsUpdates = enabled
    }

    /// Observed on the main queue: these are backed by UserDefaults, whose
    /// change notifications can arrive on any thread.
    private func mirrorPreferences(of updater: SPUUpdater) {
        observations = [
            updater.publisher(for: \.automaticallyChecksForUpdates)
                .receive(on: DispatchQueue.main)
                .sink { [weak self] in self?.checksAutomatically = $0 },
            updater.publisher(for: \.automaticallyDownloadsUpdates)
                .receive(on: DispatchQueue.main)
                .sink { [weak self] in self?.installsAutomatically = $0 },
        ]
    }
}

// MARK: - Automatic installs

extension UpdateController: SPUUpdaterDelegate {

    /// A menu bar app can run for weeks, so waiting for a quit is not enough:
    /// offer the restart in the menu. Quitting still installs the update.
    func updater(
        _ updater: SPUUpdater,
        willInstallUpdateOnQuit item: SUAppcastItem,
        immediateInstallationBlock immediateInstallHandler: @escaping () -> Void
    ) -> Bool {
        installAndRelaunch = immediateInstallHandler
        status = .readyToInstall(version: item.displayVersionString)
        return true
    }

    func updaterWillRelaunchApplication(_ updater: SPUUpdater) {
        isRelaunching = true
    }

    /// Also called when a check simply finds nothing new. After a real failure
    /// the install handler is dead, so go back to offering a check.
    func updater(_ updater: SPUUpdater, didAbortWithError error: any Error) {
        installAndRelaunch = nil
        isRelaunching = false
        status = .idle
        if (error as NSError).code != Int(SUError.noUpdateError.rawValue) {
            logger.error("Update failed: \(error.localizedDescription, privacy: .public)")
        }
    }
}

// MARK: - Updates found in the background

extension UpdateController: @preconcurrency SPUStandardUserDriverDelegate {

    var supportsGentleScheduledUpdateReminders: Bool { true }

    /// Sparkle may show its window only when that won't interrupt the user.
    /// Otherwise the menu item and a notification announce the update.
    func standardUserDriverShouldHandleShowingScheduledUpdate(
        _ update: SUAppcastItem, andInImmediateFocus immediateFocus: Bool
    ) -> Bool {
        immediateFocus
    }

    func standardUserDriverWillHandleShowingUpdate(
        _ handleShowingUpdate: Bool, forUpdate update: SUAppcastItem,
        state: SPUUserUpdateState
    ) {
        guard !handleShowingUpdate else { return }
        status = .available(version: update.displayVersionString)
        UpdateNotification.post(version: update.displayVersionString)
    }

    func standardUserDriverDidReceiveUserAttention(forUpdate update: SUAppcastItem) {
        UpdateNotification.remove()
    }

    func standardUserDriverWillFinishUpdateSession() {
        UpdateNotification.remove()
        if case .available = status { status = .idle }
    }
}
