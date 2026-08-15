import XCTest
@testable import IonCaptureCore

final class ImageScalerTests: XCTestCase {

    func testDisabledReturnsOriginalInstance() throws {
        let image = try makeImage(width: 100, height: 60)
        let result = ImageScaler.downscaledIfNeeded(image, scale: 2, enabled: false)
        XCTAssertTrue(result === image)
    }

    func testScale1ReturnsOriginalEvenWhenEnabled() throws {
        let image = try makeImage(width: 100, height: 60)
        let result = ImageScaler.downscaledIfNeeded(image, scale: 1, enabled: true)
        XCTAssertTrue(result === image)
    }

    func testRetinaImageIsHalved() throws {
        let image = try makeImage(width: 100, height: 60)
        let result = ImageScaler.downscaledIfNeeded(image, scale: 2, enabled: true)
        XCTAssertEqual(result.width, 50)
        XCTAssertEqual(result.height, 30)
    }

    func testOddPixelSizesRoundUpToAtLeastOne() throws {
        let image = try makeImage(width: 3, height: 1)
        let result = ImageScaler.downscaledIfNeeded(image, scale: 2, enabled: true)
        XCTAssertEqual(result.width, 2)
        XCTAssertEqual(result.height, 1)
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
}
