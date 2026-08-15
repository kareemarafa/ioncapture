import AppKit
import IonCaptureCore
import ScreenCaptureKit

enum CaptureEngineError: Error, LocalizedError {
    case displayNotFound
    case windowNotFound
    case emptySelection
    case permissionStale

    var errorDescription: String? {
        switch self {
        case .displayNotFound: "The target display is no longer available."
        case .windowNotFound: "The target window is no longer available."
        case .emptySelection: "The selection was empty."
        case .permissionStale:
            "macOS revoked Screen Recording access after the app was updated. "
            + "Toggle IonCapture off and on in System Settings → Privacy & "
            + "Security → Screen & System Audio Recording, then try again."
        }
    }
}

/// A captured frame plus the screen scale it was taken at.
struct CapturedImage {
    let image: CGImage
    let scale: CGFloat
}

/// ScreenCaptureKit wrapper for still captures. All rects are in **global
/// top-left-origin points** (CG display coordinates), matching SCDisplay.frame.
/// Filter/configuration patterns ported from Snapzy (BSD-3) — see
/// THIRD_PARTY_LICENSES.md.
@MainActor
final class CaptureEngine {

    /// Area of one display, identified by CGDirectDisplayID.
    func captureArea(
        globalRect: CGRect,
        displayID: CGDirectDisplayID,
        scale: CGFloat
    ) async throws -> CapturedImage {
        let content = try await SCShareableContent.excludingDesktopWindows(
            false, onScreenWindowsOnly: true)
        let display = try requireDisplay(displayID, in: content)

        let aligned = SelectionGeometry.pixelAligned(globalRect, scale: scale)
        let sourceRect = aligned.offsetBy(
            dx: -display.frame.minX, dy: -display.frame.minY)
        guard SelectionGeometry.meetsMinimumSize(sourceRect) else {
            throw CaptureEngineError.emptySelection
        }

        let configuration = makeConfiguration(
            pointSize: aligned.size, scale: scale, showsCursor: false)
        configuration.sourceRect = sourceRect

        let filter = makeDisplayFilter(display: display, content: content)
        let image = try await SCScreenshotManager.captureImage(
            contentFilter: filter, configuration: configuration)
        return CapturedImage(image: image, scale: scale)
    }

    /// One entire display.
    func captureDisplay(
        displayID: CGDirectDisplayID,
        scale: CGFloat,
        showsCursor: Bool
    ) async throws -> CapturedImage {
        let content = try await SCShareableContent.excludingDesktopWindows(
            false, onScreenWindowsOnly: true)
        let display = try requireDisplay(displayID, in: content)

        let configuration = makeConfiguration(
            pointSize: display.frame.size, scale: scale, showsCursor: showsCursor)
        let filter = makeDisplayFilter(display: display, content: content)
        let image = try await SCScreenshotManager.captureImage(
            contentFilter: filter, configuration: configuration)
        return CapturedImage(image: image, scale: scale)
    }

    /// A single window, captured independently of the desktop.
    func captureWindow(
        windowID: CGWindowID,
        scale: CGFloat
    ) async throws -> CapturedImage {
        let content = try await SCShareableContent.excludingDesktopWindows(
            false, onScreenWindowsOnly: true)
        guard let window = content.windows.first(where: { $0.windowID == windowID })
        else {
            throw CaptureEngineError.windowNotFound
        }

        let configuration = makeConfiguration(
            pointSize: window.frame.size, scale: scale, showsCursor: false)
        let filter = SCContentFilter(desktopIndependentWindow: window)
        let image = try await SCScreenshotManager.captureImage(
            contentFilter: filter, configuration: configuration)
        return CapturedImage(image: image, scale: scale)
    }

    // MARK: - Helpers

    /// Granted-but-stale Screen Recording access makes ScreenCaptureKit
    /// return empty content instead of throwing — surface that clearly.
    private func requireDisplay(
        _ displayID: CGDirectDisplayID, in content: SCShareableContent
    ) throws -> SCDisplay {
        if let display = content.displays.first(where: { $0.displayID == displayID }) {
            return display
        }
        throw content.displays.isEmpty
            ? CaptureEngineError.permissionStale
            : CaptureEngineError.displayNotFound
    }

    private func makeConfiguration(
        pointSize: CGSize,
        scale: CGFloat,
        showsCursor: Bool
    ) -> SCStreamConfiguration {
        let configuration = SCStreamConfiguration()
        configuration.width = max(1, Int((pointSize.width * scale).rounded()))
        configuration.height = max(1, Int((pointSize.height * scale).rounded()))
        configuration.showsCursor = showsCursor
        configuration.scalesToFit = false
        if #available(macOS 14.2, *) {
            configuration.captureResolution = .best
        }
        return configuration
    }

    /// Display filter that keeps everything except our own windows (so a
    /// lingering Quick Access Overlay never appears inside a capture).
    private func makeDisplayFilter(
        display: SCDisplay,
        content: SCShareableContent
    ) -> SCContentFilter {
        guard let bundleID = Bundle.main.bundleIdentifier else {
            return SCContentFilter(display: display, excludingWindows: [])
        }
        let ownApps = content.applications.filter { $0.bundleIdentifier == bundleID }
        guard !ownApps.isEmpty else {
            return SCContentFilter(display: display, excludingWindows: [])
        }
        return SCContentFilter(
            display: display, excludingApplications: ownApps, exceptingWindows: [])
    }
}
