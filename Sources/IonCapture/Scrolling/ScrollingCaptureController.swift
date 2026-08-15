import AppKit
import ApplicationServices
import IonCaptureCore
import SwiftUI

/// Scrolling capture: after the user selects an area over scrollable content,
/// auto-scrolls it with synthetic wheel events, captures a frame per step and
/// stitches the frames into one tall image (Core `ImageStitcher`).
@MainActor
enum ScrollingCapture {

    private static let maxFrames = 30
    private static let maxTotalPixelHeight = 40000
    private static let settleDelay: Duration = .milliseconds(450)

    /// Posting synthetic scroll events requires Accessibility access.
    /// Prompts (and explains) on first use; returns whether we can proceed.
    static func ensureAccessibilityPermission() -> Bool {
        // Literal instead of kAXTrustedCheckOptionPrompt: the C global is
        // rejected under Swift 6 strict concurrency.
        let promptKey = "AXTrustedCheckOptionPrompt"
        if AXIsProcessTrustedWithOptions([promptKey: false] as CFDictionary) {
            return true
        }
        let alert = NSAlert()
        alert.messageText = "Accessibility permission needed"
        alert.informativeText = """
        Scrolling capture scrolls the page for you, which needs Accessibility \
        access. Enable IonCapture in System Settings → Privacy & Security → \
        Accessibility, then try again.
        """
        alert.addButton(withTitle: "Request Access")
        alert.addButton(withTitle: "Cancel")
        NSApp.activate(ignoringOtherApps: true)
        if alert.runModal() == .alertFirstButtonReturn {
            _ = AXIsProcessTrustedWithOptions([promptKey: true] as CFDictionary)
        }
        return false
    }

    /// Runs the scroll-capture loop. Returns nil when cancelled before any
    /// content was captured.
    static func run(
        selection: AreaSelection, engine: CaptureEngine
    ) async throws -> CapturedImage? {
        let stopPanel = StopPanel(near: selection)
        defer { stopPanel.close() }

        // The synthetic wheel events go to whatever is under the cursor.
        CGWarpMouseCursorPosition(CGPoint(
            x: selection.globalRect.midX, y: selection.globalRect.midY))

        var frames: [CGImage] = []
        var offsets: [Int] = []
        var previousHashes: [UInt64]?
        var totalHeight = 0

        while frames.count < maxFrames, totalHeight < maxTotalPixelHeight,
              !stopPanel.isStopped {
            let captured = try await engine.captureArea(
                globalRect: selection.globalRect,
                displayID: selection.displayID,
                scale: selection.scale)
            guard let hashes = ImageStitcher.rowHashes(of: captured.image) else {
                break
            }

            if let previous = previousHashes {
                guard let offset = ImageStitcher.scrollOffset(
                    previous: previous, next: hashes)
                else {
                    break  // bottom reached or content changed unrecognizably
                }
                offsets.append(offset)
                totalHeight += offset
            } else {
                totalHeight = captured.image.height
            }
            frames.append(captured.image)
            previousHashes = hashes
            stopPanel.update(frameCount: frames.count)

            postScrollEvent(pointsDown: selection.globalRect.height * 0.6)
            try await Task.sleep(for: settleDelay)
        }

        guard let first = frames.first else { return nil }
        if frames.count == 1 {
            return CapturedImage(image: first, scale: selection.scale)
        }
        let composed = ImageStitcher.compose(frames: frames, offsets: offsets)
        return CapturedImage(image: composed ?? first, scale: selection.scale)
    }

    private static func postScrollEvent(pointsDown: CGFloat) {
        guard
            let event = CGEvent(
                scrollWheelEvent2Source: nil,
                units: .pixel,
                wheelCount: 1,
                wheel1: Int32(-pointsDown),
                wheel2: 0,
                wheel3: 0)
        else { return }
        event.post(tap: .cghidEventTap)
    }
}

/// Small floating "capturing… stop" control shown above the selected area.
@MainActor
private final class StopPanel {

    private var panel: NSPanel?
    private let model = StopPanelModel()

    var isStopped: Bool { model.stopped }

    init(near selection: AreaSelection) {
        let panel = NSPanel(
            contentRect: NSRect(x: 0, y: 0, width: 240, height: 44),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.level = .screenSaver
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.contentView = NSHostingView(rootView: StopPanelView(model: model))

        // Above the selection (global top-left -> Cocoa bottom-left flip).
        let primaryHeight = NSScreen.screens.first?.frame.maxY ?? 0
        let cocoaTop = primaryHeight - selection.globalRect.minY
        panel.setFrameOrigin(NSPoint(
            x: selection.globalRect.midX - 120,
            y: min(cocoaTop + 8, primaryHeight - 52)))
        panel.orderFrontRegardless()
        self.panel = panel
    }

    func update(frameCount: Int) {
        model.frameCount = frameCount
    }

    func close() {
        panel?.orderOut(nil)
        panel = nil
    }
}

@MainActor
@Observable
private final class StopPanelModel {
    var frameCount = 0
    var stopped = false
}

private struct StopPanelView: View {
    @Bindable var model: StopPanelModel

    var body: some View {
        HStack(spacing: 10) {
            ProgressView().controlSize(.small)
            Text("Scrolling… \(model.frameCount)")
                .font(.system(size: 12, weight: .medium))
            Button("Stop") { model.stopped = true }
                .buttonStyle(.borderedProminent)
                .controlSize(.small)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(.regularMaterial, in: Capsule())
    }
}
