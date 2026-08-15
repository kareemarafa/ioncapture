// Renders Resources/MenuBarGlyph.svg (the app icon's marquee glyph) into
// 1x/2x PNGs for the menu bar template image. Usage:
//   swift Scripts/make-menubar-icon.swift <out-18.png> <out-36.png>
import AppKit

guard CommandLine.arguments.count == 3 else {
    fatalError("usage: make-menubar-icon.swift <out-18.png> <out-36.png>")
}

let svgPath = "Resources/MenuBarGlyph.svg"
guard let glyph = NSImage(contentsOfFile: svgPath) else {
    fatalError("Could not load \(svgPath) — SVG rendering unavailable?")
}

func render(canvas: CGFloat, to path: String) {
    let image = NSImage(size: NSSize(width: canvas, height: canvas))
    image.lockFocus()
    // Fit the wide glyph (626x416) into the square canvas with margin.
    let aspect = glyph.size.width / max(1, glyph.size.height)
    let width = canvas * 0.92
    let height = width / aspect
    glyph.draw(
        in: NSRect(
            x: (canvas - width) / 2, y: (canvas - height) / 2,
            width: width, height: height),
        from: .zero,
        operation: .sourceOver,
        fraction: 1)
    image.unlockFocus()

    guard
        let tiff = image.tiffRepresentation,
        let bitmap = NSBitmapImageRep(data: tiff),
        let png = bitmap.representation(using: .png, properties: [:])
    else {
        fatalError("Could not render \(path)")
    }
    try! png.write(to: URL(fileURLWithPath: path))
    print("Wrote \(path)")
}

render(canvas: 18, to: CommandLine.arguments[1])
render(canvas: 36, to: CommandLine.arguments[2])
