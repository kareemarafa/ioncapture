import AppKit
import IonCaptureCore
import SwiftUI

/// One annotation-editor window per capture file. Windows are tracked in a
/// registry so re-opening the same file focuses the existing editor.
@MainActor
final class EditorWindowController: NSObject, NSWindowDelegate {

    private static var openEditors: [URL: EditorWindowController] = [:]

    /// Called after an editor window closes, with the file the user ended up
    /// with (the Save As destination when one was chosen). The app re-shows
    /// the Quick Access thumbnail here so the result can be dragged out.
    static var onFinished: ((URL) -> Void)?

    private let viewModel: EditorViewModel
    private var window: NSWindow?
    private var saveObserver: NSObjectProtocol?
    /// The file the thumbnail should show after close (updated by Save As).
    private var presentedFileURL: URL

    /// Opens (or focuses) the editor for a capture file.
    static func open(fileURL: URL) {
        if let existing = openEditors[fileURL] {
            existing.window?.makeKeyAndOrderFront(nil)
            NSApp.activate(ignoringOtherApps: true)
            return
        }
        guard let (image, scale) = loadImage(at: fileURL) else {
            let alert = NSAlert()
            alert.messageText = "Could not open capture"
            alert.informativeText = "The file \(fileURL.lastPathComponent) "
                + "could not be read as an image."
            NSApp.activate(ignoringOtherApps: true)
            alert.runModal()
            return
        }
        let controller = EditorWindowController(
            viewModel: EditorViewModel(
                baseImage: image, scale: scale, fileURL: fileURL))
        openEditors[fileURL] = controller
        controller.show()
    }

    /// Reads the image plus its backing scale from the embedded DPI metadata.
    private static func loadImage(at url: URL) -> (CGImage, CGFloat)? {
        guard
            let source = CGImageSourceCreateWithURL(url as CFURL, nil),
            let image = CGImageSourceCreateImageAtIndex(source, 0, nil)
        else {
            return nil
        }
        var scale: CGFloat = 1
        if let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil)
            as? [CFString: Any],
            let dpi = properties[kCGImagePropertyDPIWidth] as? Double, dpi > 0 {
            scale = max(1, CGFloat(dpi / 72).rounded())
        }
        return (image, scale)
    }

    private init(viewModel: EditorViewModel) {
        self.viewModel = viewModel
        self.presentedFileURL = viewModel.fileURL
        super.init()
    }

    private func show() {
        let contentSize = fittedContentSize()
        let window = NSWindow(
            contentRect: NSRect(origin: .zero, size: contentSize),
            styleMask: [.titled, .closable, .miniaturizable, .resizable],
            backing: .buffered,
            defer: false)
        window.title = viewModel.fileURL.lastPathComponent
        window.isReleasedWhenClosed = false
        window.delegate = self
        window.contentMinSize = NSSize(width: 720, height: 320)
        window.contentView = NSHostingView(
            rootView: EditorRootView(
                viewModel: viewModel,
                onSave: { [weak self] in self?.performSave() },
                onSaveAs: { [weak self] in self?.performSaveAs() }))
        window.center()
        self.window = window

        saveObserver = NotificationCenter.default.addObserver(
            forName: .editorSaveRequested,
            object: viewModel,
            queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.performSave() }
        }

        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
    }

    /// Image size in points plus toolbar, capped to the visible screen area.
    private func fittedContentSize() -> NSSize {
        let toolbarHeight: CGFloat = 40
        let imageSize = viewModel.imagePointSize
        let available = (NSScreen.main?.visibleFrame.size)
            ?? NSSize(width: 1440, height: 900)
        let maxCanvas = NSSize(
            width: available.width * 0.9,
            height: available.height * 0.9 - toolbarHeight)
        let fit = min(
            1, maxCanvas.width / imageSize.width, maxCanvas.height / imageSize.height)
        return NSSize(
            width: max(720, imageSize.width * fit),
            height: imageSize.height * fit + toolbarHeight)
    }

    // MARK: - Saving

    /// Saving from the toolbar/⌘S also closes the editor, returning the user
    /// to the draggable thumbnail. `closeAfter: false` is used by the
    /// close-confirmation path, which manages the close itself.
    private func performSave(closeAfter: Bool = true) {
        do {
            try viewModel.save()
            if closeAfter {
                window?.close()
            }
        } catch {
            presentError("Could not save", error)
        }
    }

    private func performSaveAs() {
        guard let window else { return }
        let panel = NSSavePanel()
        panel.directoryURL = viewModel.fileURL.deletingLastPathComponent()
        panel.nameFieldStringValue = viewModel.fileURL.lastPathComponent
        panel.beginSheetModal(for: window) { [weak self] response in
            guard response == .OK, let destination = panel.url else { return }
            MainActor.assumeIsolated {
                do {
                    try self?.viewModel.saveAs(to: destination)
                    self?.presentedFileURL = destination
                    self?.window?.close()
                } catch {
                    self?.presentError("Could not save", error)
                }
            }
        }
    }

    private func presentError(_ title: String, _ error: Error) {
        let alert = NSAlert()
        alert.messageText = title
        alert.informativeText = error.localizedDescription
        alert.runModal()
    }

    // MARK: - NSWindowDelegate

    func windowShouldClose(_ sender: NSWindow) -> Bool {
        guard viewModel.isDirty else { return true }
        let alert = NSAlert()
        alert.messageText = "Save changes to \(viewModel.fileURL.lastPathComponent)?"
        alert.informativeText = "Your annotations will be lost otherwise."
        alert.addButton(withTitle: "Save")
        alert.addButton(withTitle: "Discard")
        alert.addButton(withTitle: "Cancel")
        switch alert.runModal() {
        case .alertFirstButtonReturn:
            performSave(closeAfter: false)
            return !viewModel.isDirty
        case .alertSecondButtonReturn:
            return true
        default:
            return false
        }
    }

    func windowWillClose(_ notification: Notification) {
        if let saveObserver {
            NotificationCenter.default.removeObserver(saveObserver)
        }
        Self.openEditors.removeValue(forKey: viewModel.fileURL)
        Self.onFinished?(presentedFileURL)
    }
}

// MARK: - Root view

struct EditorRootView: View {
    let viewModel: EditorViewModel
    let onSave: () -> Void
    let onSaveAs: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            EditorToolbarView(
                viewModel: viewModel, onSave: onSave, onSaveAs: onSaveAs)
            EditorCanvasRepresentable(viewModel: viewModel)
        }
    }
}

private struct EditorCanvasRepresentable: NSViewRepresentable {
    let viewModel: EditorViewModel

    func makeNSView(context: Context) -> EditorCanvasView {
        EditorCanvasView(viewModel: viewModel)
    }

    func updateNSView(_ nsView: EditorCanvasView, context: Context) {
        // Reading these here subscribes the representable to tool/selection
        // changes so the canvas redraws its chrome.
        _ = viewModel.tool
        _ = viewModel.selectedID
        nsView.needsDisplay = true
    }
}
