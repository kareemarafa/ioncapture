import CoreGraphics
import Vision

/// On-device text recognition (nothing leaves the Mac).
public enum TextRecognizer {

    /// Recognized lines in reading order, joined with newlines.
    /// Returns an empty string when no text is found.
    ///
    /// `perform` is synchronous, so results are read from the request once it
    /// returns. Do not add a completion handler: Vision reports a failure both
    /// to the handler and by throwing, and forwarding both crashed the app.
    public static func recognizeText(in image: CGImage) async throws -> String {
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.usesLanguageCorrection = true
        request.automaticallyDetectsLanguage = true

        try VNImageRequestHandler(cgImage: image).perform([request])

        // Vision uses bottom-left normalized coordinates: sort
        // top-to-bottom, then left-to-right.
        return (request.results ?? [])
            .sorted {
                if abs($0.boundingBox.midY - $1.boundingBox.midY) > 0.02 {
                    return $0.boundingBox.midY > $1.boundingBox.midY
                }
                return $0.boundingBox.minX < $1.boundingBox.minX
            }
            .compactMap { $0.topCandidates(1).first?.string }
            .joined(separator: "\n")
    }
}
