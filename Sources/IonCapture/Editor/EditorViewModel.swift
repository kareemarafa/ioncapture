import AppKit
import IonCaptureCore

/// State and actions for one editor window. The document itself is the
/// immutable `EditorHistory`/`EditorState` pair from Core.
@MainActor
@Observable
final class EditorViewModel {

    let baseImage: CGImage
    let scale: CGFloat
    let fileURL: URL
    /// Image size in points (annotation coordinate space).
    let imagePointSize: CGSize

    private(set) var history: EditorHistory
    var selectedID: UUID?
    var tool: EditorTool = .draw(.arrow)
    var color: AnnotationColor = .red
    var lineWidth: CGFloat = 4
    var arrowCurved = false
    var textStyle: TextAnnotationStyle = .plain
    /// Aspect lock for the crop tool (width/height; nil = free).
    var cropAspect: CGFloat?
    private(set) var isDirty = false

    var onContentChanged: (() -> Void)?

    var state: EditorState { history.present }

    init(baseImage: CGImage, scale: CGFloat, fileURL: URL) {
        self.baseImage = baseImage
        self.scale = scale
        self.fileURL = fileURL
        self.imagePointSize = CGSize(
            width: CGFloat(baseImage.width) / scale,
            height: CGFloat(baseImage.height) / scale)
        self.history = EditorHistory(initial: EditorState())
    }

    var fontSize: CGFloat { 12 + lineWidth * 3 }

    var currentStyle: AnnotationStyle {
        AnnotationStyle(
            color: color, lineWidth: lineWidth, fontSize: fontSize,
            arrowCurved: arrowCurved, textStyle: textStyle)
    }

    // MARK: - Background frame (undoable document state)

    var background: EditorBackground { state.background }

    func setBackgroundFill(_ fill: EditorBackground.Fill?) {
        var updated = state.background
        updated.fill = fill
        if fill != nil, updated.padding == 0 {
            updated.padding = 30
            updated.shadow = true
        }
        commit(state.withBackground(updated))
    }

    func setBackgroundPadding(_ padding: CGFloat) {
        var updated = state.background
        updated.padding = padding
        commit(state.withBackground(updated))
    }

    func toggleBackgroundShadow() {
        var updated = state.background
        updated.shadow.toggle()
        commit(state.withBackground(updated))
    }

    func setBackgroundAspect(_ aspect: CGFloat?) {
        var updated = state.background
        updated.aspect = aspect
        commit(state.withBackground(updated))
    }

    // MARK: - Document mutations (each pushes one undo step)

    func commit(_ newState: EditorState) {
        history.push(newState)
        isDirty = true
        onContentChanged?()
    }

    func undo() {
        history.undo()
        isDirty = true
        selectedID = nil
        onContentChanged?()
    }

    func redo() {
        history.redo()
        isDirty = true
        selectedID = nil
        onContentChanged?()
    }

    var canUndo: Bool { history.canUndo }
    var canRedo: Bool { history.canRedo }

    func deleteSelection() {
        guard let selectedID else { return }
        commit(state.removing(selectedID))
        self.selectedID = nil
    }

    // MARK: - Export

    func flattened() -> CGImage {
        AnnotationRenderer.flatten(baseImage: baseImage, state: state, scale: scale)
    }

    func copyToClipboard() {
        let image = flattened()
        // Stage the flattened result as a real temp file too: some paste
        // targets only take file references, and the original capture file
        // doesn't contain unsaved annotations. The hourly sweep cleans it up.
        var stagedURL: URL?
        let directory = TemporaryCaptureCleaner.directory
        if let data = try? ImageEncoder.encode(image, as: .png, scale: scale) {
            try? FileManager.default.createDirectory(
                at: directory, withIntermediateDirectories: true)
            let baseName = fileURL.deletingPathExtension().lastPathComponent
            let staged = directory.appendingPathComponent(
                "\(baseName) annotated.png")
            if (try? data.write(to: staged, options: .atomic)) != nil {
                stagedURL = staged
            }
        }
        PasteboardWriter.copy(image: image, scale: scale, fileURL: stagedURL)
    }

    /// Writes the flattened image over the capture file. Throws so the
    /// window controller can surface failures.
    func save() throws {
        let format: ImageFormat =
            fileURL.pathExtension.lowercased() == "jpg" ? .jpeg(quality: 0.9) : .png
        let data = try ImageEncoder.encode(flattened(), as: format, scale: scale)
        try data.write(to: fileURL, options: .atomic)
        try? FileManager.default.setAttributes(
            [.posixPermissions: 0o600], ofItemAtPath: fileURL.path)
        isDirty = false
    }

    func saveAs(to destination: URL) throws {
        let format: ImageFormat =
            destination.pathExtension.lowercased() == "jpg" ? .jpeg(quality: 0.9) : .png
        let data = try ImageEncoder.encode(flattened(), as: format, scale: scale)
        try data.write(to: destination, options: .atomic)
        try? FileManager.default.setAttributes(
            [.posixPermissions: 0o600], ofItemAtPath: destination.path)
        isDirty = false
    }
}
