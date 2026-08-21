import AppKit
import IonCaptureCore
import UniformTypeIdentifiers

/// Loads an image file together with the backing scale recorded in its DPI
/// metadata (72 × scale, as written by ImageEncoder).
enum CGImageFile {
    static func load(_ url: URL) -> (image: CGImage, scale: CGFloat)? {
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
}

/// Every clipboard copy goes through here so all of them carry the same
/// types, on a SINGLE pasteboard item: PNG + TIFF data (exactly what the
/// system screenshot tool provides, so every paste target recognizes the
/// image), optionally the file URL (so Finder-style targets paste the file),
/// plus the nspasteboard.org "transient" marker so clipboard managers skip
/// history. One item is load-bearing — writing the URL as a second item made
/// multi-item paste targets insert the image twice.
///
/// Deliberately NOT marked `org.nspasteboard.ConcealedType`: concealed is for
/// passwords, and some paste handlers refuse concealed content outright —
/// which made pasting captures fail entirely.
@MainActor
enum PasteboardWriter {

    private static let transientType =
        NSPasteboard.PasteboardType("org.nspasteboard.TransientType")

    static func copy(
        image: CGImage,
        scale: CGFloat,
        fileURL: URL? = nil,
        to pasteboard: NSPasteboard = .general
    ) {
        pasteboard.clearContents()

        let item = NSPasteboardItem()
        if let png = try? ImageEncoder.encode(image, as: .png, scale: scale) {
            item.setData(png, forType: .png)
        }
        let pointSize = NSSize(
            width: CGFloat(image.width) / max(1, scale),
            height: CGFloat(image.height) / max(1, scale))
        if let tiff = NSImage(cgImage: image, size: pointSize).tiffRepresentation {
            item.setData(tiff, forType: .tiff)
        }
        // The file URL must live on the SAME item as the image data: a second
        // pasteboard item makes multi-item-aware paste targets insert the
        // image twice (once from data, once resolved from the URL).
        if let fileURL {
            item.setString(fileURL.absoluteString, forType: .fileURL)
        }
        item.setString("", forType: transientType)

        pasteboard.writeObjects([item])
    }

    /// Copies an image file's content (thumbnail Copy button).
    static func copy(contentsOf url: URL) {
        guard let loaded = CGImageFile.load(url) else { return }
        copy(image: loaded.image, scale: loaded.scale, fileURL: url)
    }
}
