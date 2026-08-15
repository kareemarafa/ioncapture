import AppKit
import IonCaptureCore
import UserNotifications

/// Fans a finished capture out to disk, clipboard, sound, notification,
/// history and the Quick Access Overlay, per current settings.
/// Shape follows Snapzy's PostCaptureActionHandler (BSD-3), with
/// constructor-injected dependencies instead of singletons.
@MainActor
final class PostCaptureRouter {

    private let settingsProvider: () -> AppSettings
    private let historyStore: HistoryStore
    private let quickAccess: QuickAccessPanelController

    init(
        settingsProvider: @escaping () -> AppSettings,
        historyStore: HistoryStore,
        quickAccess: QuickAccessPanelController
    ) {
        self.settingsProvider = settingsProvider
        self.historyStore = historyStore
        self.quickAccess = quickAccess
    }

    /// Handles one captured image end to end. Errors surface as alerts —
    /// a failed save must never be silent.
    func handle(_ captured: CapturedImage) {
        let settings = settingsProvider()

        let image = ImageScaler.downscaledIfNeeded(
            captured.image,
            scale: captured.scale,
            enabled: settings.downscaleRetina)

        do {
            let data = try ImageEncoder.encode(image, as: settings.format)
            let url = try write(data: data, settings: settings)

            if settings.copyToClipboard {
                copyToClipboard(image: image, fileURL: settings.saveToDisk ? url : nil)
            }
            if settings.saveToDisk {
                historyStore.recordCapture(at: url)
            }
            if settings.playSound {
                CaptureSoundPlayer.play()
            }
            if settings.showNotification {
                postNotification(for: url, savedToDisk: settings.saveToDisk)
            }
            if settings.showQuickAccessOverlay {
                quickAccess.show(
                    fileURL: url,
                    savedToDisk: settings.saveToDisk,
                    dismissAfter: settings.overlayDismissSeconds)
            }
        } catch {
            presentError(error)
        }
    }

    // MARK: - Disk

    /// Always writes a file: to the configured folder when auto-save is on,
    /// otherwise to a temp folder so the overlay can still drag/save it.
    private func write(data: Data, settings: AppSettings) throws -> URL {
        let directory: URL
        if settings.saveToDisk {
            directory = settings.resolvedSaveDirectory
        } else {
            directory = FileManager.default.temporaryDirectory
                .appendingPathComponent("IonCapture", isDirectory: true)
        }
        try FileManager.default.createDirectory(
            at: directory, withIntermediateDirectories: true)

        let baseName = FilenameTemplate.render(settings.filenameTemplate, date: Date())
        let url = FilenameTemplate.uniqueURL(
            directory: directory,
            baseName: baseName,
            fileExtension: settings.format.fileExtension,
            fileExists: { FileManager.default.fileExists(atPath: $0.path) })
        try data.write(to: url, options: .atomic)
        // Screenshots are sensitive: keep them owner-only regardless of where
        // the user pointed the save folder (shared or synced volumes included).
        try? FileManager.default.setAttributes(
            [.posixPermissions: 0o600], ofItemAtPath: url.path)
        return url
    }

    // MARK: - Clipboard

    private func copyToClipboard(image: CGImage, fileURL: URL?) {
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        let nsImage = NSImage(
            cgImage: image, size: NSSize(width: image.width, height: image.height))
        var objects: [NSPasteboardWriting] = [nsImage]
        if let fileURL {
            objects.append(fileURL as NSURL)
        }
        pasteboard.writeObjects(objects)
        PasteboardPrivacy.markSensitive(pasteboard)
    }

    // MARK: - Notification

    private func postNotification(for url: URL, savedToDisk: Bool) {
        // UNUserNotificationCenter traps when running outside an app bundle.
        guard Bundle.main.bundleIdentifier != nil else { return }
        let content = UNMutableNotificationContent()
        content.title = "Screenshot captured"
        content.body = savedToDisk
            ? "Saved as \(url.lastPathComponent)"
            : "Copied to clipboard"
        content.userInfo = ["path": url.path]
        let request = UNNotificationRequest(
            identifier: UUID().uuidString, content: content, trigger: nil)
        UNUserNotificationCenter.current().add(request)
    }

    private func presentError(_ error: Error) {
        let alert = NSAlert()
        alert.messageText = "Capture could not be completed"
        alert.informativeText = error.localizedDescription
        NSApp.activate(ignoringOtherApps: true)
        alert.runModal()
    }
}

/// Screenshots on the general pasteboard can leak: clipboard managers store
/// them, and Universal Clipboard syncs them to the user's other devices.
/// macOS has no public opt-out for Universal Clipboard, so we set the widely
/// honored nspasteboard.org marker types (respected by clipboard managers)
/// and document the residual caveat in the README.
@MainActor
enum PasteboardPrivacy {
    static func markSensitive(_ pasteboard: NSPasteboard) {
        pasteboard.setString(
            "", forType: NSPasteboard.PasteboardType("org.nspasteboard.TransientType"))
        pasteboard.setString(
            "", forType: NSPasteboard.PasteboardType("org.nspasteboard.ConcealedType"))
    }
}

/// Plays the classic macOS screenshot sound with graceful fallbacks.
@MainActor
enum CaptureSoundPlayer {
    private static let grabSoundPath = "/System/Library/Components/CoreAudio.component"
        + "/Contents/SharedSupport/SystemSounds/system/Grab.aif"

    static func play() {
        if let sound = NSSound(contentsOfFile: grabSoundPath, byReference: true) {
            sound.play()
        } else if let fallback = NSSound(named: "Pop") {
            fallback.play()
        }
    }
}
