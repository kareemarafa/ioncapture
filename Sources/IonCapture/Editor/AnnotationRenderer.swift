import AppKit
import CoreImage
import CoreImage.CIFilterBuiltins
import IonCaptureCore

/// Draws annotations into a CGContext whose coordinate space is image points
/// with a top-left origin (the canvas view is flipped; flatten applies its own
/// flip transform). Also produces the final flattened export image.
enum AnnotationRenderer {

    private static let ciContext = CIContext()

    // MARK: - Drawing

    static func draw(
        _ annotations: [Annotation],
        in context: CGContext,
        baseImage: CGImage,
        imagePointSize: CGSize,
        scale: CGFloat
    ) {
        drawSpotlights(annotations, in: context, imagePointSize: imagePointSize)

        for annotation in annotations {
            switch annotation.kind {
            case .spotlight:
                continue  // handled by the pre-pass
            case .line:
                strokeSegment(annotation, in: context, arrowhead: false)
            case .arrow:
                strokeSegment(annotation, in: context, arrowhead: true)
            case .rectangle:
                context.setStrokeColor(cgColor(annotation.style.color))
                context.setLineWidth(annotation.style.lineWidth)
                context.stroke(annotation.rect)
            case .filledRectangle:
                context.setFillColor(cgColor(annotation.style.color))
                context.fill(annotation.rect)
            case .ellipse:
                context.setStrokeColor(cgColor(annotation.style.color))
                context.setLineWidth(annotation.style.lineWidth)
                context.strokeEllipse(in: annotation.rect)
            case .pen:
                strokePath(annotation, in: context, blend: .normal,
                           width: annotation.style.lineWidth, alpha: 1)
            case .highlighter:
                strokePath(annotation, in: context, blend: .multiply,
                           width: annotation.style.lineWidth * 4, alpha: 0.4)
            case .text:
                drawText(annotation)
            case .counter:
                drawCounter(annotation, in: context)
            case .blur:
                drawPixelated(
                    annotation, in: context, baseImage: baseImage,
                    imagePointSize: imagePointSize, scale: scale)
            case .gaussianBlur:
                drawGaussianBlur(
                    annotation, in: context, baseImage: baseImage,
                    imagePointSize: imagePointSize, scale: scale)
            }
        }
    }

    /// Spotlight pre-pass: dim the whole image except the marked areas.
    /// Built in a transparency layer with `.clear` punches rather than an
    /// even-odd fill, whose parity re-darkens overlapping spotlights
    /// (review finding).
    private static func drawSpotlights(
        _ annotations: [Annotation],
        in context: CGContext,
        imagePointSize: CGSize
    ) {
        let spotlights = annotations.filter { $0.kind == .spotlight }
        guard !spotlights.isEmpty else { return }
        context.saveGState()
        context.beginTransparencyLayer(auxiliaryInfo: nil)
        context.setFillColor(CGColor(gray: 0, alpha: 0.55))
        context.fill(CGRect(origin: .zero, size: imagePointSize))
        context.setBlendMode(.clear)
        for spotlight in spotlights {
            context.fill(spotlight.rect)
        }
        context.endTransparencyLayer()
        context.restoreGState()
    }

    private static func strokeSegment(
        _ annotation: Annotation, in context: CGContext, arrowhead: Bool
    ) {
        let width = annotation.style.lineWidth
        context.setStrokeColor(cgColor(annotation.style.color))
        context.setFillColor(cgColor(annotation.style.color))
        context.setLineWidth(width)
        context.setLineCap(.round)

        let headLength = max(10, width * 3.5)
        let tip = annotation.end
        let tangentOrigin: CGPoint

        if arrowhead, annotation.style.arrowCurved {
            let control = AnnotationGeometry.curvedArrowControlPoint(
                from: annotation.start, to: annotation.end)
            context.move(to: annotation.start)
            context.addQuadCurve(to: annotation.end, control: control)
            context.strokePath()
            tangentOrigin = control
        } else {
            var shaftEnd = annotation.end
            let angle = atan2(
                annotation.end.y - annotation.start.y,
                annotation.end.x - annotation.start.x)
            if arrowhead {
                // Shorten the shaft so it doesn't poke through the head's tip.
                shaftEnd = CGPoint(
                    x: shaftEnd.x - cos(angle) * headLength * 0.6,
                    y: shaftEnd.y - sin(angle) * headLength * 0.6)
            }
            context.move(to: annotation.start)
            context.addLine(to: shaftEnd)
            context.strokePath()
            tangentOrigin = annotation.start
        }

        guard arrowhead else { return }
        let angle = atan2(tip.y - tangentOrigin.y, tip.x - tangentOrigin.x)
        let spread: CGFloat = .pi / 7
        let left = CGPoint(
            x: tip.x - headLength * cos(angle - spread),
            y: tip.y - headLength * sin(angle - spread))
        let right = CGPoint(
            x: tip.x - headLength * cos(angle + spread),
            y: tip.y - headLength * sin(angle + spread))
        context.move(to: tip)
        context.addLine(to: left)
        context.addLine(to: right)
        context.closePath()
        context.fillPath()
    }

    private static func strokePath(
        _ annotation: Annotation,
        in context: CGContext,
        blend: CGBlendMode,
        width: CGFloat,
        alpha: CGFloat
    ) {
        guard annotation.points.count > 1 else { return }
        context.saveGState()
        context.setBlendMode(blend)
        context.setAlpha(alpha)
        context.setStrokeColor(cgColor(annotation.style.color))
        context.setLineWidth(width)
        context.setLineCap(.round)
        context.setLineJoin(.round)
        context.addPath(smoothedPath(annotation.points))
        context.strokePath()
        context.restoreGState()
    }

    /// Catmull-Rom smoothing: freehand strokes render as flowing curves
    /// instead of jagged polylines.
    private static func smoothedPath(_ points: [CGPoint]) -> CGPath {
        let path = CGMutablePath()
        guard points.count > 2 else {
            path.addLines(between: points)
            return path
        }
        path.move(to: points[0])
        for index in 0..<(points.count - 1) {
            let p0 = points[max(0, index - 1)]
            let p1 = points[index]
            let p2 = points[index + 1]
            let p3 = points[min(points.count - 1, index + 2)]
            let c1 = CGPoint(
                x: p1.x + (p2.x - p0.x) / 6, y: p1.y + (p2.y - p0.y) / 6)
            let c2 = CGPoint(
                x: p2.x - (p3.x - p1.x) / 6, y: p2.y - (p3.y - p1.y) / 6)
            path.addCurve(to: p2, control1: c1, control2: c2)
        }
        return path
    }

    // MARK: - Text

    private static func drawText(_ annotation: Annotation) {
        guard !annotation.text.isEmpty else { return }
        let origin = annotation.rect.origin

        if annotation.style.textStyle == .boxed {
            NSColor.black.withAlphaComponent(0.65).setFill()
            NSBezierPath(
                roundedRect: annotation.rect, xRadius: 6, yRadius: 6
            ).fill()
            attributedText(annotation).draw(
                at: CGPoint(x: origin.x + 6, y: origin.y + 3))
        } else {
            attributedText(annotation).draw(
                with: annotation.rect, options: [.usesLineFragmentOrigin])
        }
    }

    static func attributedText(_ annotation: Annotation) -> NSAttributedString {
        var attributes: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(
                ofSize: annotation.style.fontSize, weight: .semibold),
            .foregroundColor: nsColor(annotation.style.color),
        ]
        switch annotation.style.textStyle {
        case .plain, .boxed:
            let shadow = NSShadow()
            shadow.shadowColor = NSColor.black.withAlphaComponent(0.4)
            shadow.shadowBlurRadius = 2
            shadow.shadowOffset = NSSize(width: 0, height: 1)
            attributes[.shadow] = shadow
        case .outlined:
            let color = annotation.style.color
            let luminance =
                0.299 * color.red + 0.587 * color.green + 0.114 * color.blue
            attributes[.strokeColor] =
                luminance > 0.5 ? NSColor.black : NSColor.white
            attributes[.strokeWidth] = -3.0  // negative = fill + stroke
        }
        return NSAttributedString(string: annotation.text, attributes: attributes)
    }

    /// Rect the text occupies for the given style (box padding included).
    static func textDisplaySize(_ annotation: Annotation) -> CGSize {
        let size = attributedText(annotation).size()
        let padding: CGSize = annotation.style.textStyle == .boxed
            ? CGSize(width: 12, height: 6)
            : CGSize(width: 4, height: 2)
        return CGSize(
            width: size.width + padding.width, height: size.height + padding.height)
    }

    private static func drawCounter(_ annotation: Annotation, in context: CGContext) {
        let radius = annotation.counterRadius
        let circle = CGRect(
            x: annotation.start.x - radius, y: annotation.start.y - radius,
            width: radius * 2, height: radius * 2)
        context.setFillColor(cgColor(annotation.style.color))
        context.fillEllipse(in: circle)

        let label = NSAttributedString(
            string: "\(annotation.number)",
            attributes: [
                .font: NSFont.systemFont(ofSize: radius * 1.1, weight: .bold),
                .foregroundColor: NSColor.white,
            ])
        let size = label.size()
        label.draw(at: CGPoint(
            x: annotation.start.x - size.width / 2,
            y: annotation.start.y - size.height / 2))
    }

    // MARK: - Redaction (pixelate / blur)

    private static func drawPixelated(
        _ annotation: Annotation,
        in context: CGContext,
        baseImage: CGImage,
        imagePointSize: CGSize,
        scale: CGFloat
    ) {
        guard let (patch, rect) = redactionPatch(
            annotation, baseImage: baseImage,
            imagePointSize: imagePointSize, scale: scale)
        else { return }

        // Downsample hard, then upscale with no interpolation = mosaic blocks.
        let blockSize: CGFloat = max(8, annotation.style.lineWidth * 3)
        let smallWidth = max(1, Int(rect.width / blockSize))
        let smallHeight = max(1, Int(rect.height / blockSize))
        guard
            let small = CGContext(
                data: nil, width: smallWidth, height: smallHeight,
                bitsPerComponent: 8, bytesPerRow: 0,
                space: CGColorSpace(name: CGColorSpace.sRGB)!,
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else { return }
        small.interpolationQuality = .medium
        small.draw(patch, in: CGRect(x: 0, y: 0, width: smallWidth, height: smallHeight))
        guard let mosaic = small.makeImage() else { return }

        drawFlippedImage(mosaic, in: rect, context: context) { context in
            // Randomized per-block noise so the original content cannot be
            // reconstructed from the block averages (seeded by annotation id
            // for stable re-rendering).
            var rng = SeededRandom(seed: annotation.id)
            var y: CGFloat = 0
            while y < rect.height {
                var x: CGFloat = 0
                while x < rect.width {
                    let jitter = rng.nextUnit()
                    let gray: CGFloat = jitter > 0.5 ? 1 : 0
                    context.setFillColor(
                        CGColor(gray: gray, alpha: 0.02 + 0.06 * abs(jitter - 0.5)))
                    context.fill(CGRect(
                        x: x, y: y, width: blockSize, height: blockSize))
                    x += blockSize
                }
                y += blockSize
            }
        }
    }

    private static func drawGaussianBlur(
        _ annotation: Annotation,
        in context: CGContext,
        baseImage: CGImage,
        imagePointSize: CGSize,
        scale: CGFloat
    ) {
        guard let (patch, rect) = redactionPatch(
            annotation, baseImage: baseImage,
            imagePointSize: imagePointSize, scale: scale)
        else { return }

        let radius = (10 + annotation.style.lineWidth * 3) * scale
        let input = CIImage(cgImage: patch).clampedToExtent()
        let filter = CIFilter.gaussianBlur()
        filter.inputImage = input
        filter.radius = Float(radius)
        guard
            let output = filter.outputImage?.cropped(
                to: CGRect(x: 0, y: 0, width: patch.width, height: patch.height)),
            let blurred = ciContext.createCGImage(output, from: output.extent)
        else { return }

        drawFlippedImage(blurred, in: rect, context: context, andThen: { _ in })
    }

    /// Pixel patch of the base image under a redaction annotation.
    private static func redactionPatch(
        _ annotation: Annotation,
        baseImage: CGImage,
        imagePointSize: CGSize,
        scale: CGFloat
    ) -> (CGImage, CGRect)? {
        let rect = annotation.rect.intersection(
            CGRect(origin: .zero, size: imagePointSize))
        guard !rect.isEmpty else { return nil }
        let pixelRect = CGRect(
            x: rect.minX * scale, y: rect.minY * scale,
            width: rect.width * scale, height: rect.height * scale)
        guard let patch = baseImage.cropping(to: pixelRect) else { return nil }
        return (patch, rect)
    }

    /// The surrounding space is top-left flipped; CG image drawing expects
    /// bottom-left, so flip locally around the patch rect. `andThen` runs in
    /// the patch's local top-left space (for overlays like pixelate noise).
    private static func drawFlippedImage(
        _ image: CGImage,
        in rect: CGRect,
        context: CGContext,
        andThen extra: (CGContext) -> Void
    ) {
        context.saveGState()
        context.interpolationQuality = .none
        context.clip(to: rect)
        context.translateBy(x: rect.minX, y: rect.maxY)
        context.scaleBy(x: 1, y: -1)
        context.draw(
            image, in: CGRect(x: 0, y: 0, width: rect.width, height: rect.height))
        context.scaleBy(x: 1, y: -1)
        context.translateBy(x: 0, y: -rect.height)
        extra(context)
        context.restoreGState()
    }

    // MARK: - Flatten (export)

    /// Base image + annotations + crop + background frame, at full pixel
    /// resolution.
    static func flatten(
        baseImage: CGImage, state: EditorState, scale: CGFloat
    ) -> CGImage {
        let width = baseImage.width
        let height = baseImage.height
        guard
            let context = CGContext(
                data: nil, width: width, height: height,
                bitsPerComponent: 8, bytesPerRow: 0,
                space: baseImage.colorSpace ?? CGColorSpace(name: CGColorSpace.sRGB)!,
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else {
            return baseImage
        }

        context.draw(
            baseImage, in: CGRect(x: 0, y: 0, width: width, height: height))

        // Switch to top-left image-point space for the annotation pass.
        context.translateBy(x: 0, y: CGFloat(height))
        context.scaleBy(x: scale, y: -scale)

        let imagePointSize = CGSize(
            width: CGFloat(width) / scale, height: CGFloat(height) / scale)
        let previous = NSGraphicsContext.current
        NSGraphicsContext.current = NSGraphicsContext(
            cgContext: context, flipped: true)
        draw(
            state.annotations, in: context, baseImage: baseImage,
            imagePointSize: imagePointSize, scale: scale)
        NSGraphicsContext.current = previous

        guard var result = context.makeImage() else { return baseImage }
        if let crop = state.cropRect {
            let pixelCrop = CGRect(
                x: crop.minX * scale, y: crop.minY * scale,
                width: crop.width * scale, height: crop.height * scale)
            if let cropped = result.cropping(to: pixelCrop.integral) {
                result = cropped
            }
        }
        if state.background.isEnabled {
            result = framed(result, background: state.background, scale: scale)
        }
        return result
    }

    /// Applies the background frame: fill, centered content, optional shadow.
    private static func framed(
        _ image: CGImage, background: EditorBackground, scale: CGFloat
    ) -> CGImage {
        let contentPoints = CGSize(
            width: CGFloat(image.width) / scale,
            height: CGFloat(image.height) / scale)
        let canvasPoints = background.framedCanvasSize(for: contentPoints)
        let width = Int(canvasPoints.width * scale)
        let height = Int(canvasPoints.height * scale)
        guard
            let context = CGContext(
                data: nil, width: width, height: height,
                bitsPerComponent: 8, bytesPerRow: 0,
                space: image.colorSpace ?? CGColorSpace(name: CGColorSpace.sRGB)!,
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else {
            return image
        }

        let full = CGRect(x: 0, y: 0, width: width, height: height)
        switch background.fill {
        case .color(let color):
            context.setFillColor(cgColor(color))
            context.fill(full)
        case .gradient(let top, let bottom):
            if let gradient = CGGradient(
                colorsSpace: CGColorSpace(name: CGColorSpace.sRGB),
                colors: [cgColor(bottom), cgColor(top)] as CFArray,
                locations: [0, 1]) {
                context.drawLinearGradient(
                    gradient,
                    start: CGPoint(x: full.midX, y: 0),
                    end: CGPoint(x: full.midX, y: full.maxY),
                    options: [])
            }
        case nil:
            break
        }

        if background.shadow {
            context.setShadow(
                offset: CGSize(width: 0, height: -6 * scale),
                blur: 16 * scale,
                color: CGColor(gray: 0, alpha: 0.35))
        }
        let origin = CGPoint(
            x: (CGFloat(width) - CGFloat(image.width)) / 2,
            y: (CGFloat(height) - CGFloat(image.height)) / 2)
        context.draw(
            image,
            in: CGRect(
                origin: origin,
                size: CGSize(width: image.width, height: image.height)))
        return context.makeImage() ?? image
    }

    // MARK: - Colors

    static func cgColor(_ color: AnnotationColor) -> CGColor {
        CGColor(
            red: color.red, green: color.green, blue: color.blue,
            alpha: color.alpha)
    }

    static func nsColor(_ color: AnnotationColor) -> NSColor {
        NSColor(
            srgbRed: color.red, green: color.green, blue: color.blue,
            alpha: color.alpha)
    }
}

/// Tiny deterministic RNG (SplitMix64) seeded from an annotation id, so
/// randomized pixelation renders identically in preview and export.
private struct SeededRandom {
    private var state: UInt64

    init(seed: UUID) {
        let bytes = withUnsafeBytes(of: seed.uuid) { buffer in
            buffer.reduce(UInt64(0xABCD_EF01)) { ($0 << 5) &+ $0 &+ UInt64($1) }
        }
        state = bytes
    }

    mutating func nextUnit() -> CGFloat {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        z = z ^ (z >> 31)
        return CGFloat(z % 10_000) / 10_000
    }
}
