import CoreGraphics
import Foundation

/// Optional CleanShot-style framing: white space around the capture with a
/// soft drop shadow under the image.
public enum ImagePadder {

    /// Padding on each side, in points (multiplied by the capture scale).
    public static let defaultPadding: CGFloat = 30

    /// Returns the original image untouched when disabled; otherwise a new
    /// image with white padding and a drop shadow. Falls back to the
    /// original if the drawing context cannot be created.
    public static func padded(
        _ image: CGImage,
        scale: CGFloat,
        enabled: Bool,
        padding: CGFloat = defaultPadding
    ) -> CGImage {
        guard enabled else { return image }

        let inset = padding * max(1, scale)
        let width = image.width + Int(inset * 2)
        let height = image.height + Int(inset * 2)
        guard
            let context = CGContext(
                data: nil, width: width, height: height,
                bitsPerComponent: 8, bytesPerRow: 0,
                space: image.colorSpace ?? CGColorSpace(name: CGColorSpace.sRGB)!,
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else {
            return image
        }

        context.setFillColor(CGColor(gray: 1, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))

        // Bottom-left space: a negative y offset drops the shadow below the
        // image visually.
        context.setShadow(
            offset: CGSize(width: 0, height: -6 * max(1, scale)),
            blur: 16 * max(1, scale),
            color: CGColor(gray: 0, alpha: 0.35))
        context.draw(
            image,
            in: CGRect(
                x: inset, y: inset,
                width: CGFloat(image.width), height: CGFloat(image.height)))

        return context.makeImage() ?? image
    }
}
