import XCTest
@testable import IonCaptureCore

final class ImagePadderTests: XCTestCase {

    func testDisabledReturnsOriginalInstance() throws {
        let image = try makeImage(width: 40, height: 20)
        let result = ImagePadder.padded(image, scale: 2, enabled: false)
        XCTAssertTrue(result === image)
    }

    func testPaddedDimensionsAddPaddingOnAllSides() throws {
        let image = try makeImage(width: 40, height: 20)
        let result = ImagePadder.padded(image, scale: 2, enabled: true)
        // 30pt padding at 2x = 60px per side.
        XCTAssertEqual(result.width, 40 + 120)
        XCTAssertEqual(result.height, 20 + 120)
    }

    func testPaddingIsWhiteAndContentSurvivesAtOffset() throws {
        let image = try makeImage(width: 8, height: 8)  // solid blue
        let result = ImagePadder.padded(image, scale: 1, enabled: true)
        let pixels = try XCTUnwrap(rgba(of: result))

        func pixel(_ x: Int, _ y: Int) -> (r: UInt8, g: UInt8, b: UInt8) {
            let offset = (y * result.width + x) * 4
            return (pixels[offset], pixels[offset + 1], pixels[offset + 2])
        }

        // Corner is pure white background.
        let corner = pixel(2, 2)
        XCTAssertEqual(corner.r, 255)
        XCTAssertEqual(corner.g, 255)
        XCTAssertEqual(corner.b, 255)

        // Center of the canvas is the original blue content.
        let center = pixel(result.width / 2, result.height / 2)
        XCTAssertEqual(center.b, 255)
        XCTAssertLessThan(center.r, 40)
    }

    // MARK: - composited (window capture framing)

    func testCompositedClearBackgroundKeepsAlpha() throws {
        let image = try makeImage(width: 10, height: 10)
        let result = ImagePadder.composited(
            image, scale: 1, padding: 20, background: .clear, shadow: false)
        XCTAssertEqual(result.width, 50)
        let pixels = try XCTUnwrap(rgba(of: result))
        XCTAssertEqual(pixels[3], 0, "corner must stay transparent")
    }

    func testCompositedBlackBackground() throws {
        let image = try makeImage(width: 10, height: 10)
        let result = ImagePadder.composited(
            image, scale: 1, padding: 20, background: .black, shadow: false)
        let pixels = try XCTUnwrap(rgba(of: result))
        XCTAssertEqual(pixels[0], 0)
        XCTAssertEqual(pixels[3], 255, "corner must be opaque")
    }

    func testCompositedZeroPaddingWithoutShadowReturnsOriginal() throws {
        let image = try makeImage(width: 10, height: 10)
        let result = ImagePadder.composited(
            image, scale: 2, padding: 0, background: .clear, shadow: false)
        XCTAssertTrue(result === image)
    }

    private func makeImage(width: Int, height: Int) throws -> CGImage {
        let context = try XCTUnwrap(CGContext(
            data: nil, width: width, height: height,
            bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpace(name: CGColorSpace.sRGB)!,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        context.setFillColor(CGColor(red: 0, green: 0, blue: 1, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        return try XCTUnwrap(context.makeImage())
    }

    private func rgba(of image: CGImage) -> [UInt8]? {
        var data = [UInt8](repeating: 0, count: image.width * image.height * 4)
        guard let context = CGContext(
            data: &data, width: image.width, height: image.height,
            bitsPerComponent: 8, bytesPerRow: image.width * 4,
            space: CGColorSpace(name: CGColorSpace.sRGB)!,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else { return nil }
        context.draw(
            image,
            in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
        return data
    }
}
