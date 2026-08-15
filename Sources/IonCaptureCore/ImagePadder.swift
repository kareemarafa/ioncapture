import CoreGraphics
import Foundation

/// Background behind a padded/framed capture.
public enum PadBackground: String, Equatable, Sendable, Codable, CaseIterable {
    case clear
    case white
    case black
}

/// CleanShot-style framing: space around the capture with an optional
/// drop shadow, over a transparent or solid background.
public enum ImagePadder {

    /// Padding on each side, in points (multiplied by the capture scale).
    public static let defaultPadding: CGFloat = 30

    /// The classic "Add space around captures" treatment: white + shadow.
    /// Returns the original image untouched when disabled.
    public static func padded(
        _ image: CGImage,
        scale: CGFloat,
        enabled: Bool,
        padding: CGFloat = defaultPadding
    ) -> CGImage {
        guard enabled else { return image }
        return composited(
            image, scale: scale, padding: padding, background: .white,
            shadow: true)
    }

    /// General compositor (window captures use it for shadow + padding +
    /// background). No-op when there is nothing to draw. Falls back to the
    /// original if the drawing context cannot be created.
    public static func composited(
        _ image: CGImage,
        scale: CGFloat,
        padding: CGFloat,
        background: PadBackground,
        shadow: Bool
    ) -> CGImage {
        guard padding > 0 || shadow else { return image }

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

        switch background {
        case .clear:
            break  // context starts fully transparent
        case .white:
            context.setFillColor(CGColor(gray: 1, alpha: 1))
            context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        case .black:
            context.setFillColor(CGColor(gray: 0, alpha: 1))
            context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        }

        if shadow {
            // Bottom-left space: a negative y offset drops the shadow below
            // the image visually.
            context.setShadow(
                offset: CGSize(width: 0, height: -6 * max(1, scale)),
                blur: 16 * max(1, scale),
                color: CGColor(gray: 0, alpha: 0.35))
        }
        context.draw(
            image,
            in: CGRect(
                x: inset, y: inset,
                width: CGFloat(image.width), height: CGFloat(image.height)))

        return context.makeImage() ?? image
    }
}
