import XCTest
@testable import IonCaptureCore

final class ImageStitcherTests: XCTestCase {

    /// Tall synthetic "document": each row's color varies with its index so
    /// offsets are unambiguous.
    private func makeDocument(width: Int, height: Int) throws -> CGImage {
        let context = try XCTUnwrap(CGContext(
            data: nil, width: width, height: height,
            bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpace(name: CGColorSpace.sRGB)!,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        for row in 0..<height {
            let hue = CGFloat(row % 251) / 251
            context.setFillColor(CGColor(
                red: hue, green: CGFloat((row * 7) % 97) / 97,
                blue: CGFloat((row * 13) % 53) / 53, alpha: 1))
            // CG contexts are bottom-left; flip so "row" means top-down row.
            context.fill(CGRect(x: 0, y: height - 1 - row, width: width, height: 1))
        }
        return try XCTUnwrap(context.makeImage())
    }

    private func viewport(
        of document: CGImage, fromRow: Int, height: Int
    ) throws -> CGImage {
        try XCTUnwrap(document.cropping(
            to: CGRect(x: 0, y: fromRow, width: document.width, height: height)))
    }

    func testScrollOffsetDetected() throws {
        let document = try makeDocument(width: 60, height: 400)
        let first = try viewport(of: document, fromRow: 0, height: 120)
        let second = try viewport(of: document, fromRow: 70, height: 120)

        let firstHashes = try XCTUnwrap(ImageStitcher.rowHashes(of: first))
        let secondHashes = try XCTUnwrap(ImageStitcher.rowHashes(of: second))
        XCTAssertEqual(
            ImageStitcher.scrollOffset(previous: firstHashes, next: secondHashes),
            70)
    }

    // Review finding: frames not taller than the minimum overlap used to
    // trap with an invalid range instead of returning nil.
    func testTinyFramesReturnNilInsteadOfCrashing() {
        let short = [UInt64](repeating: 1, count: 15)
        let other = [UInt64](repeating: 2, count: 15)
        XCTAssertNil(ImageStitcher.scrollOffset(previous: short, next: other))
        let boundary = Array(UInt64(0)..<21)
        XCTAssertNil(ImageStitcher.scrollOffset(
            previous: boundary, next: boundary.map { $0 &+ 1 }))
    }

    func testIdenticalFramesReturnNilOffset() throws {
        let document = try makeDocument(width: 60, height: 400)
        let frame = try viewport(of: document, fromRow: 50, height: 120)
        let hashes = try XCTUnwrap(ImageStitcher.rowHashes(of: frame))
        XCTAssertNil(ImageStitcher.scrollOffset(previous: hashes, next: hashes))
    }

    func testUnrelatedFramesReturnNilOffset() throws {
        let document = try makeDocument(width: 60, height: 400)
        let noise = try makeDocument(width: 60, height: 120)
        let first = try viewport(of: document, fromRow: 0, height: 120)
        let firstHashes = try XCTUnwrap(ImageStitcher.rowHashes(of: first))
        let noiseHashes = try XCTUnwrap(ImageStitcher.rowHashes(of: noise))
        // Different row-color formulas produce no overlapping run.
        XCTAssertNil(ImageStitcher.scrollOffset(
            previous: firstHashes, next: Array(noiseHashes.reversed())))
    }

    func testFixedHeaderToleratedWhenDetectingOffset() throws {
        let document = try makeDocument(width: 60, height: 400)
        let header = try makeDocument(width: 60, height: 20)

        func withHeader(_ body: CGImage) throws -> CGImage {
            let width = body.width
            let height = body.height
            let context = try XCTUnwrap(CGContext(
                data: nil, width: width, height: height,
                bitsPerComponent: 8, bytesPerRow: 0,
                space: CGColorSpace(name: CGColorSpace.sRGB)!,
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
            context.draw(body, in: CGRect(x: 0, y: 0, width: width, height: height))
            // Fixed 20px header at the top (top = high y in CG space).
            context.draw(
                header,
                in: CGRect(x: 0, y: height - 20, width: width, height: 20))
            return try XCTUnwrap(context.makeImage())
        }

        let first = try withHeader(viewport(of: document, fromRow: 0, height: 150))
        let second = try withHeader(viewport(of: document, fromRow: 80, height: 150))
        let firstHashes = try XCTUnwrap(ImageStitcher.rowHashes(of: first))
        let secondHashes = try XCTUnwrap(ImageStitcher.rowHashes(of: second))
        XCTAssertEqual(
            ImageStitcher.scrollOffset(previous: firstHashes, next: secondHashes),
            80)
    }

    func testComposeReassemblesTheDocument() throws {
        let document = try makeDocument(width: 60, height: 300)
        let first = try viewport(of: document, fromRow: 0, height: 120)
        let second = try viewport(of: document, fromRow: 90, height: 120)
        let third = try viewport(of: document, fromRow: 180, height: 120)

        let composed = try XCTUnwrap(ImageStitcher.compose(
            frames: [first, second, third], offsets: [90, 90]))
        XCTAssertEqual(composed.width, 60)
        XCTAssertEqual(composed.height, 300)

        let expected = try viewport(of: document, fromRow: 0, height: 300)
        XCTAssertEqual(
            ImageStitcher.rowHashes(of: composed),
            ImageStitcher.rowHashes(of: expected))
    }
}
