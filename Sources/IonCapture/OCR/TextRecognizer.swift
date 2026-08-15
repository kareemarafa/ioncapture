import CoreGraphics
import Vision

/// On-device text recognition (nothing leaves the Mac).
enum TextRecognizer {

    /// Recognized lines in reading order, joined with newlines.
    /// Returns an empty string when no text is found.
    static func recognizeText(in image: CGImage) async throws -> String {
        try await withCheckedThrowingContinuation { continuation in
            let request = VNRecognizeTextRequest { request, error in
                if let error {
                    continuation.resume(throwing: error)
                    return
                }
                let observations =
                    (request.results as? [VNRecognizedTextObservation]) ?? []
                // Vision uses bottom-left normalized coordinates: sort
                // top-to-bottom, then left-to-right.
                let lines = observations
                    .sorted {
                        if abs($0.boundingBox.midY - $1.boundingBox.midY) > 0.02 {
                            return $0.boundingBox.midY > $1.boundingBox.midY
                        }
                        return $0.boundingBox.minX < $1.boundingBox.minX
                    }
                    .compactMap { $0.topCandidates(1).first?.string }
                continuation.resume(returning: lines.joined(separator: "\n"))
            }
            request.recognitionLevel = .accurate
            request.usesLanguageCorrection = true
            request.automaticallyDetectsLanguage = true

            do {
                try VNImageRequestHandler(cgImage: image).perform([request])
            } catch {
                continuation.resume(throwing: error)
            }
        }
    }
}
