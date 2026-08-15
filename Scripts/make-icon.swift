// Builds the 1024px master for AppIcon.icns.
// With Resources/AppIcon-source.png (the designed icon, full-bleed 1024
// squircle): insets it to the macOS convention — the squircle occupies
// 824x824 of the 1024 canvas — so it sits correctly next to system icons.
// Without it: draws the original placeholder glyph.
import AppKit

let canvas: CGFloat = 1024
let outputPath = CommandLine.arguments.count > 1
    ? CommandLine.arguments[1] : "icon-1024.png"

let image = NSImage(size: NSSize(width: canvas, height: canvas))
image.lockFocus()

let sourcePath = "Resources/AppIcon-source.png"
if let source = NSImage(contentsOfFile: sourcePath) {
    let side: CGFloat = 824  // Apple's macOS icon grid
    let inset = (canvas - side) / 2
    source.draw(
        in: NSRect(x: inset, y: inset, width: side, height: side),
        from: .zero,
        operation: .sourceOver,
        fraction: 1)
} else {
    // Placeholder: indigo tile with viewfinder brackets.
    let inset: CGFloat = canvas * 0.09
    let tileRect = NSRect(
        x: inset, y: inset, width: canvas - inset * 2, height: canvas - inset * 2)
    let tile = NSBezierPath(
        roundedRect: tileRect, xRadius: canvas * 0.2, yRadius: canvas * 0.2)
    let gradient = NSGradient(
        starting: NSColor(calibratedRed: 0.28, green: 0.20, blue: 0.85, alpha: 1),
        ending: NSColor(calibratedRed: 0.55, green: 0.25, blue: 0.95, alpha: 1))!
    gradient.draw(in: tile, angle: -60)

    let stroke = NSBezierPath()
    stroke.lineWidth = canvas * 0.045
    stroke.lineCapStyle = .round
    let center = canvas / 2
    let arm: CGFloat = canvas * 0.13
    let span: CGFloat = canvas * 0.26
    for (dx, dy) in [(-1.0, 1.0), (1.0, 1.0), (-1.0, -1.0), (1.0, -1.0)] {
        let cornerX = center + CGFloat(dx) * span
        let cornerY = center + CGFloat(dy) * span
        stroke.move(to: NSPoint(x: cornerX - CGFloat(dx) * arm, y: cornerY))
        stroke.line(to: NSPoint(x: cornerX, y: cornerY))
        stroke.line(to: NSPoint(x: cornerX, y: cornerY - CGFloat(dy) * arm))
    }
    NSColor.white.setStroke()
    stroke.stroke()

    let lensRadius = canvas * 0.085
    NSColor.white.setFill()
    NSBezierPath(ovalIn: NSRect(
        x: center - lensRadius, y: center - lensRadius,
        width: lensRadius * 2, height: lensRadius * 2)).fill()
}

image.unlockFocus()

guard
    let tiff = image.tiffRepresentation,
    let bitmap = NSBitmapImageRep(data: tiff),
    let png = bitmap.representation(using: .png, properties: [:])
else {
    fatalError("Could not render icon bitmap")
}
try png.write(to: URL(fileURLWithPath: outputPath))
print("Wrote \(outputPath)")
