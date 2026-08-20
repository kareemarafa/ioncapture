import AppKit
import SwiftUI

/// Floating "pinned" screenshots: a captured image kept above all windows as
/// a reference. Drag anywhere to move; Esc, ⌘W, the hover ✕ or the context
/// menu close it. Multiple pins can coexist.
@MainActor
final class PinnedWindowController: NSObject, NSWindowDelegate {

    private static var pins: [PinnedWindowController] = []
    private static var cascadeOffset: CGFloat = 0

    /// Temp files a pin still references must survive the stale sweep — the
    /// pin's Copy / Show in Finder / Annotate actions read them from disk.
    static var currentURLs: [URL] { pins.map(\.fileURL) }

    private let fileURL: URL
    private var window: NSWindow?

    static func pin(fileURL: URL) {
        guard let loaded = CGImageFile.load(fileURL) else {
            NSSound.beep()
            return
        }
        let controller = PinnedWindowController(fileURL: fileURL)
        pins.append(controller)
        controller.show(image: loaded.image, scale: loaded.scale)
    }

    private init(fileURL: URL) {
        self.fileURL = fileURL
        super.init()
    }

    private func show(image: CGImage, scale: CGFloat) {
        let pointSize = NSSize(
            width: CGFloat(image.width) / scale,
            height: CGFloat(image.height) / scale)
        let screen = NSScreen.main ?? NSScreen.screens[0]
        let maxSize = NSSize(
            width: screen.visibleFrame.width * 0.6,
            height: screen.visibleFrame.height * 0.6)
        let fit = min(1, maxSize.width / pointSize.width,
                      maxSize.height / pointSize.height)
        let size = NSSize(
            width: pointSize.width * fit, height: pointSize.height * fit)

        let window = PinnedWindow(
            contentRect: NSRect(origin: .zero, size: size),
            styleMask: [.borderless, .fullSizeContentView],
            backing: .buffered,
            defer: false)
        window.onCloseRequest = { [weak self] in self?.close() }
        window.isOpaque = false
        window.backgroundColor = .clear
        window.hasShadow = true
        window.level = .floating
        window.isMovableByWindowBackground = true
        window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        window.isReleasedWhenClosed = false
        window.delegate = self
        window.contentView = NSHostingView(
            rootView: PinnedImageView(
                image: NSImage(cgImage: image, size: pointSize),
                fileURL: fileURL,
                onClose: { [weak self] in self?.close() },
                onAnnotate: { [weak self] in
                    guard let self else { return }
                    let url = self.fileURL
                    self.close()
                    EditorWindowController.open(fileURL: url)
                }))

        // Cascade pins so several don't hide each other completely.
        let frame = screen.visibleFrame
        Self.cascadeOffset =
            Self.cascadeOffset >= 120 ? 0 : Self.cascadeOffset + 24
        window.setFrameOrigin(NSPoint(
            x: frame.midX - size.width / 2 + Self.cascadeOffset,
            y: frame.midY - size.height / 2 - Self.cascadeOffset))
        window.orderFrontRegardless()
        self.window = window
    }

    func close() {
        window?.orderOut(nil)
        window?.delegate = nil
        window = nil
        Self.pins.removeAll { $0 === self }
    }

    func windowWillClose(_ notification: Notification) {
        Self.pins.removeAll { $0 === self }
    }
}

/// Borderless window that can still become key so Esc/⌘W reach it.
/// Dismissal always routes through the controller's close() so the
/// registry entry and window are actually released (a bare orderOut would
/// leak them — review finding).
private final class PinnedWindow: NSWindow {
    var onCloseRequest: (() -> Void)?

    override var canBecomeKey: Bool { true }

    override func keyDown(with event: NSEvent) {
        let escapeKeyCode: UInt16 = 53
        if event.keyCode == escapeKeyCode {
            onCloseRequest?()
            return
        }
        super.keyDown(with: event)
    }

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        if event.modifierFlags.contains(.command),
           event.charactersIgnoringModifiers?.lowercased() == "w" {
            onCloseRequest?()
            return true
        }
        return super.performKeyEquivalent(with: event)
    }
}

private struct PinnedImageView: View {
    let image: NSImage
    let fileURL: URL
    let onClose: () -> Void
    let onAnnotate: () -> Void

    @State private var isHovered = false

    var body: some View {
        ZStack(alignment: .topTrailing) {
            Image(nsImage: image)
                .resizable()
                .aspectRatio(contentMode: .fit)
            if isHovered {
                Button(action: onClose) {
                    Image(systemName: "xmark.circle.fill")
                        .symbolRenderingMode(.palette)
                        .foregroundStyle(.white, .black.opacity(0.55))
                        .font(.system(size: 18))
                }
                .buttonStyle(.plain)
                .padding(6)
                .transition(.opacity)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .strokeBorder(.white.opacity(0.3), lineWidth: 1))
        .onHover { hovering in
            withAnimation(.easeInOut(duration: 0.15)) { isHovered = hovering }
        }
        .contextMenu {
            Button("Copy") { PasteboardWriter.copy(contentsOf: fileURL) }
            Button("Show in Finder") {
                NSWorkspace.shared.activateFileViewerSelecting([fileURL])
            }
            Button("Annotate") { onAnnotate() }
            Divider()
            Button("Close") { onClose() }
        }
    }
}
