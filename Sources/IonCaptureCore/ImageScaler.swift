import CoreGraphics
import Foundation

/// Downscales Retina captures to 1x point size when the user opts in.
public enum ImageScaler {

    /// Returns the original image untouched unless downscaling is enabled and
    /// the capture was taken at a scale above 1x. Never returns a zero-sized
    /// image; falls back to the original if redrawing fails.
    public static func downscaledIfNeeded(
        _ image: CGImage,
        scale: CGFloat,
        enabled: Bool
    ) -> CGImage {
        guard enabled, scale > 1 else { return image }

        let width = max(1, Int((CGFloat(image.width) / scale).rounded()))
        let height = max(1, Int((CGFloat(image.height) / scale).rounded()))
        guard
            let context = CGContext(
                data: nil,
                width: width,
                height: height,
                bitsPerComponent: 8,
                bytesPerRow: 0,
                space: image.colorSpace ?? CGColorSpace(name: CGColorSpace.sRGB)!,
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else {
            return image
        }
        context.interpolationQuality = .high
        context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        return context.makeImage() ?? image
    }
}
