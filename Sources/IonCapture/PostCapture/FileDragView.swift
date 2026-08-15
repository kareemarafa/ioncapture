import AppKit
import SwiftUI
import UniformTypeIdentifiers

/// AppKit-backed drag source for the Quick Access thumbnail. SwiftUI's
/// `.onDrag` exports a plain `public.url`, which terminals paste as text;
/// a real `NSDraggingSession` with an `NSURL` writer produces
/// `public.file-url` — the same as dragging a file out of Finder — so drop
/// targets treat it as the image file itself.
struct FileDragView: NSViewRepresentable {
    let fileURL: URL?
    let preview: NSImage?
    let onDragStarted: () -> Void
    let onDragEnded: (_ dropped: Bool) -> Void
    var onClick: () -> Void = {}
    var onRightClick: (NSView, NSEvent) -> Void = { _, _ in }

    func makeNSView(context: Context) -> FileDragNSView {
        let view = FileDragNSView()
        update(view)
        return view
    }

    func updateNSView(_ nsView: FileDragNSView, context: Context) {
        update(nsView)
    }

    private func update(_ view: FileDragNSView) {
        view.fileURL = fileURL
        view.preview = preview
        view.onDragStarted = onDragStarted
        view.onDragEnded = onDragEnded
        view.onClick = onClick
        view.onRightClick = onRightClick
    }
}

final class FileDragNSView: NSView, NSDraggingSource {

    var fileURL: URL?
    var preview: NSImage?
    var onDragStarted: () -> Void = {}
    var onDragEnded: (_ dropped: Bool) -> Void = { _ in }
    var onClick: () -> Void = {}
    var onRightClick: (NSView, NSEvent) -> Void = { _, _ in }

    private var mouseDownLocation: NSPoint?

    // The Quick Access panel is non-activating; a drag must start on the
    // very first click without the panel becoming key.
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func mouseDown(with event: NSEvent) {
        mouseDownLocation = event.locationInWindow
    }

    override func mouseDragged(with event: NSEvent) {
        guard let start = mouseDownLocation, let fileURL else { return }
        let distance = hypot(
            event.locationInWindow.x - start.x,
            event.locationInWindow.y - start.y)
        guard distance > 4 else { return }
        mouseDownLocation = nil

        let item = NSDraggingItem(pasteboardWriter: fileURL as NSURL)
        let contents = preview ?? NSWorkspace.shared.icon(forFile: fileURL.path)
        item.setDraggingFrame(bounds, contents: contents)

        onDragStarted()
        beginDraggingSession(with: [item], event: event, source: self)
    }

    // A press that never became a drag is a click (opens the editor).
    override func mouseUp(with event: NSEvent) {
        if mouseDownLocation != nil {
            mouseDownLocation = nil
            onClick()
        }
    }

    override func rightMouseDown(with event: NSEvent) {
        onRightClick(self, event)
    }

    // MARK: - NSDraggingSource

    func draggingSession(
        _ session: NSDraggingSession,
        sourceOperationMaskFor context: NSDraggingContext
    ) -> NSDragOperation {
        .copy
    }

    func draggingSession(
        _ session: NSDraggingSession,
        endedAt screenPoint: NSPoint,
        operation: NSDragOperation
    ) {
        onDragEnded(operation != [])
    }
}
