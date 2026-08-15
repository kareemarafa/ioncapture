import Foundation
import ImageIO
import UniformTypeIdentifiers

/// Output encoding for captured images.
public enum ImageFormat: Equatable, Sendable {
    case png
    case jpeg(quality: Double)

    public var fileExtension: String {
        switch self {
        case .png: "png"
        case .jpeg: "jpg"
        }
    }

    public var utType: UTType {
        switch self {
        case .png: .png
        case .jpeg: .jpeg
        }
    }

    /// JPEG quality clamped to the valid 0...1 range; 1.0 for PNG.
    public var normalizedQuality: Double {
        switch self {
        case .png: 1.0
        case .jpeg(let quality): min(max(quality, 0.0), 1.0)
        }
    }
}

extension ImageFormat: Codable {
    private enum CodingKeys: String, CodingKey {
        case kind
        case quality
    }

    private enum Kind: String, Codable {
        case png
        case jpeg
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        switch try container.decode(Kind.self, forKey: .kind) {
        case .png:
            self = .png
        case .jpeg:
            let quality = try container.decodeIfPresent(Double.self, forKey: .quality) ?? 0.9
            self = .jpeg(quality: quality)
        }
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        switch self {
        case .png:
            try container.encode(Kind.png, forKey: .kind)
        case .jpeg(let quality):
            try container.encode(Kind.jpeg, forKey: .kind)
            try container.encode(quality, forKey: .quality)
        }
    }
}

public enum ImageEncodingError: Error, LocalizedError {
    case destinationCreationFailed
    case encodingFailed

    public var errorDescription: String? {
        switch self {
        case .destinationCreationFailed: "Could not create image destination."
        case .encodingFailed: "Could not encode the captured image."
        }
    }
}

/// Encodes a `CGImage` into file data for the chosen format via ImageIO.
public enum ImageEncoder {
    /// `scale` is the backing scale the pixels were captured at (2 on Retina).
    /// It's embedded as DPI (72 × scale) so viewers display the image at its
    /// natural on-screen size instead of one point per pixel.
    public static func encode(
        _ image: CGImage,
        as format: ImageFormat,
        scale: CGFloat = 1
    ) throws -> Data {
        let data = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(
            data, format.utType.identifier as CFString, 1, nil)
        else {
            throw ImageEncodingError.destinationCreationFailed
        }

        let dotsPerInch = 72.0 * max(1, scale)
        let properties: [CFString: Any] = [
            kCGImageDestinationLossyCompressionQuality: format.normalizedQuality,
            kCGImagePropertyDPIWidth: dotsPerInch,
            kCGImagePropertyDPIHeight: dotsPerInch,
        ]
        CGImageDestinationAddImage(destination, image, properties as CFDictionary)
        guard CGImageDestinationFinalize(destination) else {
            throw ImageEncodingError.encodingFailed
        }
        return data as Data
    }
}
