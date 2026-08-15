// Generates Resources/AppIcon.icns: an indigo gradient tile with white
// viewfinder brackets and a lens dot. Run via Scripts/make-icon.sh.
import AppKit

let canvas: CGFloat = 1024
let image = NSImage(size: NSSize(width: canvas, height: canvas))
image.lockFocus()

let inset: CGFloat = canvas * 0.09
let tileRect = NSRect(x: inset, y: inset, width: canvas - inset * 2, height: canvas - inset * 2)
let tile = NSBezierPath(roundedRect: tileRect, xRadius: canvas * 0.2, yRadius: canvas * 0.2)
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

// Viewfinder corner brackets.
for (dx, dy) in [(-1.0, 1.0), (1.0, 1.0), (-1.0, -1.0), (1.0, -1.0)] {
    let cornerX = center + CGFloat(dx) * span
    let cornerY = center + CGFloat(dy) * span
    stroke.move(to: NSPoint(x: cornerX - CGFloat(dx) * arm, y: cornerY))
    stroke.line(to: NSPoint(x: cornerX, y: cornerY))
    stroke.line(to: NSPoint(x: cornerX, y: cornerY - CGFloat(dy) * arm))
}
NSColor.white.setStroke()
stroke.stroke()

// Lens dot.
let lensRadius = canvas * 0.085
let lensRect = NSRect(
    x: center - lensRadius, y: center - lensRadius,
    width: lensRadius * 2, height: lensRadius * 2)
NSColor.white.setFill()
NSBezierPath(ovalIn: lensRect).fill()

image.unlockFocus()

guard
    let tiff = image.tiffRepresentation,
    let bitmap = NSBitmapImageRep(data: tiff),
    let png = bitmap.representation(using: .png, properties: [:])
else {
    fatalError("Could not render icon bitmap")
}
let outputPath = CommandLine.arguments.count > 1
    ? CommandLine.arguments[1] : "icon-1024.png"
try png.write(to: URL(fileURLWithPath: outputPath))
print("Wrote \(outputPath)")
