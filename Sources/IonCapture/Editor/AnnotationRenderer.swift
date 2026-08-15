import AppKit
import IonCaptureCore

/// Draws annotations into a CGContext whose coordinate space is image points
/// with a top-left origin (the canvas view is flipped; flatten applies its own
/// flip transform). Also produces the final flattened export image.
enum AnnotationRenderer {

    // MARK: - Drawing

    static func draw(
        _ annotations: [Annotation],
        in context: CGContext,
        baseImage: CGImage,
        imagePointSize: CGSize,
        scale: CGFloat
    ) {
        for annotation in annotations {
            switch annotation.kind {
            case .line:
                strokeSegment(annotation, in: context, arrowhead: false)
            case .arrow:
                strokeSegment(annotation, in: context, arrowhead: true)
            case .rectangle:
                context.setStrokeColor(cgColor(annotation.style.color))
                context.setLineWidth(annotation.style.lineWidth)
                context.stroke(annotation.rect)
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
            }
        }
    }

    private static func strokeSegment(
        _ annotation: Annotation, in context: CGContext, arrowhead: Bool
    ) {
        let width = annotation.style.lineWidth
        context.setStrokeColor(cgColor(annotation.style.color))
        context.setFillColor(cgColor(annotation.style.color))
        context.setLineWidth(width)
        context.setLineCap(.round)

        var end = annotation.end
        let angle = atan2(
            annotation.end.y - annotation.start.y,
            annotation.end.x - annotation.start.x)
        let headLength = max(10, width * 3.5)
        if arrowhead {
            // Shorten the shaft so it doesn't poke through the head's tip.
            end = CGPoint(
                x: end.x - cos(angle) * headLength * 0.6,
                y: end.y - sin(angle) * headLength * 0.6)
        }
        context.move(to: annotation.start)
        context.addLine(to: end)
        context.strokePath()

        if arrowhead {
            let tip = annotation.end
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
        context.move(to: annotation.points[0])
        for point in annotation.points.dropFirst() {
            context.addLine(to: point)
        }
        context.strokePath()
        context.restoreGState()
    }

    private static func drawText(_ annotation: Annotation) {
        guard !annotation.text.isEmpty else { return }
        attributedText(annotation).draw(
            with: CGRect(origin: annotation.rect.origin, size: annotation.rect.size),
            options: [.usesLineFragmentOrigin])
    }

    static func attributedText(_ annotation: Annotation) -> NSAttributedString {
        let shadow = NSShadow()
        shadow.shadowColor = NSColor.black.withAlphaComponent(0.4)
        shadow.shadowBlurRadius = 2
        shadow.shadowOffset = NSSize(width: 0, height: 1)
        return NSAttributedString(
            string: annotation.text,
            attributes: [
                .font: NSFont.systemFont(
                    ofSize: annotation.style.fontSize, weight: .semibold),
                .foregroundColor: nsColor(annotation.style.color),
                .shadow: shadow,
            ])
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

    private static func drawPixelated(
        _ annotation: Annotation,
        in context: CGContext,
        baseImage: CGImage,
        imagePointSize: CGSize,
        scale: CGFloat
    ) {
        let rect = annotation.rect.intersection(
            CGRect(origin: .zero, size: imagePointSize))
        guard !rect.isEmpty else { return }

        let pixelRect = CGRect(
            x: rect.minX * scale, y: rect.minY * scale,
            width: rect.width * scale, height: rect.height * scale)
        guard let patch = baseImage.cropping(to: pixelRect) else { return }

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

        // The surrounding space is top-left flipped; CG image drawing expects
        // bottom-left, so flip locally around the patch rect.
        context.saveGState()
        context.interpolationQuality = .none
        context.translateBy(x: rect.minX, y: rect.maxY)
        context.scaleBy(x: 1, y: -1)
        context.draw(
            mosaic, in: CGRect(x: 0, y: 0, width: rect.width, height: rect.height))
        context.restoreGState()
    }

    // MARK: - Flatten (export)

    /// Base image + annotations + crop, at full pixel resolution.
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

        context.draw(context: baseImage, unflippedIn:
            CGRect(x: 0, y: 0, width: width, height: height))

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
        return result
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

private extension CGContext {
    /// Draws an image in the default (bottom-left) space — helper to keep the
    /// flatten pass readable.
    func draw(context image: CGImage, unflippedIn rect: CGRect) {
        draw(image, in: rect)
    }
}
