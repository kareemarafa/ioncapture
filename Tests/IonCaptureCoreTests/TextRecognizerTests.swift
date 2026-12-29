import XCTest
@testable import IonCaptureCore

final class TextRecognizerTests: XCTestCase {

    // Vision reports one failure twice: to the request's completion handler
    // and by throwing from `perform`. Forwarding both used to resume the
    // continuation twice, which aborts the process.
    func testVisionFailureIsThrownInsteadOfCrashing() async throws {
        // Vision rejects images of 2 px or less per side.
        let image = try makeImage(width: 2, height: 2)
        do {
            let text = try await TextRecognizer.recognizeText(in: image)
            XCTFail("expected an error, got \"\(text)\"")
        } catch {
            // Expected: the error reaches the caller, which shows an alert.
        }
    }

    private func makeImage(width: Int, height: Int) throws -> CGImage {
        let context = try XCTUnwrap(CGContext(
            data: nil, width: width, height: height,
            bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpace(name: CGColorSpace.sRGB)!,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        context.setFillColor(CGColor(gray: 1, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        return try XCTUnwrap(context.makeImage())
    }
}
