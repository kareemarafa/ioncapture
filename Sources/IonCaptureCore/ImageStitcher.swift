import CoreGraphics
import Foundation

/// Pixel math for scrolling capture: detect how far the content scrolled
/// between two frames and reassemble the frames into one tall image.
/// Everything operates on top-down row indices in pixel space.
public enum ImageStitcher {

    /// Minimum fraction of overlapping rows that must match exactly for an
    /// offset to count (fixed headers/scrollbars eat into this budget).
    public static let minimumMatchFraction = 0.55
    /// Offsets computed from fewer overlapping rows than this are unreliable.
    public static let minimumOverlapRows = 20

    /// One hash per row, top-down. Colors are quantized so tiny compositing
    /// differences between frames don't break equality.
    public static func rowHashes(of image: CGImage) -> [UInt64]? {
        let width = image.width
        let height = image.height
        guard width > 0, height > 0 else { return nil }

        var buffer = [UInt8](repeating: 0, count: width * height * 4)
        guard
            let context = CGContext(
                data: &buffer, width: width, height: height,
                bitsPerComponent: 8, bytesPerRow: width * 4,
                space: CGColorSpace(name: CGColorSpace.sRGB)!,
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else {
            return nil
        }
        context.draw(
            image, in: CGRect(x: 0, y: 0, width: width, height: height))

        let sampleStride = max(1, width / 64)
        var hashes = [UInt64](repeating: 0, count: height)
        for bufferRow in 0..<height {
            // Bitmap memory is stored top-to-bottom: buffer row 0 IS the top
            // scanline, so buffer order and top-down row order coincide.
            let row = bufferRow
            var hash: UInt64 = 0xCBF2_9CE4_8422_2325  // FNV offset basis
            var column = 0
            while column < width {
                let offset = (bufferRow * width + column) * 4
                for channel in 0..<3 {
                    hash ^= UInt64(buffer[offset + channel] >> 3)
                    hash = hash &* 0x0000_0100_0000_01B3
                }
                column += sampleStride
            }
            hashes[row] = hash
        }
        return hashes
    }

    /// How many pixels the content scrolled between frames: for the right
    /// offset `s`, next[y] == previous[y + s] across the overlap. Returns nil
    /// when the frames are identical (bottom reached) or no offset matches
    /// well enough to stitch.
    public static func scrollOffset(
        previous: [UInt64], next: [UInt64]
    ) -> Int? {
        guard previous.count == next.count, !previous.isEmpty else { return nil }
        let height = previous.count
        // Frames not meaningfully taller than the minimum overlap can't be
        // stitched (and would make the search range invalid).
        guard height > minimumOverlapRows + 1 else { return nil }
        guard previous != next else { return nil }

        var bestOffset: Int?
        var bestFraction = 0.0
        for offset in 1..<(height - minimumOverlapRows) {
            let overlap = height - offset
            var matches = 0
            for y in 0..<overlap where next[y] == previous[y + offset] {
                matches += 1
            }
            let fraction = Double(matches) / Double(overlap)
            if fraction > bestFraction {
                bestFraction = fraction
                bestOffset = offset
            }
        }
        guard bestFraction >= minimumMatchFraction else { return nil }
        return bestOffset
    }

    /// Reassembles frames into one tall image. `offsets[i]` is the scroll
    /// distance between `frames[i]` and `frames[i + 1]`; overlapping regions
    /// are identical so draw order doesn't matter.
    public static func compose(frames: [CGImage], offsets: [Int]) -> CGImage? {
        guard let first = frames.first, offsets.count == frames.count - 1 else {
            return nil
        }
        let width = first.width
        let totalHeight = first.height + offsets.reduce(0, +)
        guard
            let context = CGContext(
                data: nil, width: width, height: totalHeight,
                bitsPerComponent: 8, bytesPerRow: 0,
                space: first.colorSpace ?? CGColorSpace(name: CGColorSpace.sRGB)!,
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else {
            return nil
        }

        var topRow = 0
        for (index, frame) in frames.enumerated() {
            // Convert the frame's top-down start row into CG's bottom-up y.
            let y = totalHeight - topRow - frame.height
            context.draw(
                frame,
                in: CGRect(x: 0, y: y, width: frame.width, height: frame.height))
            if index < offsets.count {
                topRow += offsets[index]
            }
        }
        return context.makeImage()
    }
}
