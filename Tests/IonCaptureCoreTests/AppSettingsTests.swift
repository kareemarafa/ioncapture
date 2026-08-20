import XCTest
@testable import IonCaptureCore

final class AppSettingsTests: XCTestCase {

    func testDefaults() {
        let settings = AppSettings.default
        XCTAssertEqual(settings.saveDirectoryPath, "~/Desktop")
        XCTAssertEqual(settings.format, .png)
        XCTAssertEqual(settings.filenameTemplate, FilenameTemplate.defaultTemplate)
        XCTAssertFalse(settings.autoSaveCaptures)
        XCTAssertTrue(settings.copyToClipboard)
        XCTAssertTrue(settings.showQuickAccessOverlay)
        XCTAssertFalse(settings.autoDismissOverlay)
        XCTAssertEqual(settings.overlayDismissSeconds, 6)
        XCTAssertTrue(settings.playSound)
        XCTAssertFalse(settings.captureAllDisplays)
        XCTAssertFalse(settings.showCursorInFullscreen)
        XCTAssertFalse(settings.downscaleRetina)
        XCTAssertFalse(settings.padCaptures)
        XCTAssertTrue(settings.freezeScreenDuringSelection)
        XCTAssertTrue(settings.windowCaptureShadow)
        XCTAssertEqual(settings.windowCapturePadding, 0)
        XCTAssertEqual(settings.windowCaptureBackground, .clear)
        XCTAssertEqual(settings.timerSeconds, 0)
    }

    func testWindowBackgroundCodableRoundTrip() throws {
        let settings = AppSettings.default.with {
            $0.windowCaptureBackground = .black
            $0.windowCapturePadding = 30
            $0.timerSeconds = 5
        }
        let data = try JSONEncoder().encode(settings)
        let decoded = try JSONDecoder().decode(AppSettings.self, from: data)
        XCTAssertEqual(decoded, settings)
    }

    func testWithReturnsModifiedCopyWithoutTouchingOriginal() {
        let original = AppSettings.default
        let modified = original.with { $0.autoSaveCaptures = true }
        XCTAssertTrue(modified.autoSaveCaptures)
        XCTAssertFalse(original.autoSaveCaptures)
        XCTAssertEqual(modified.format, original.format)
    }

    func testCodableRoundTrip() throws {
        let settings = AppSettings.default.with {
            $0.format = .jpeg(quality: 0.8)
            $0.saveDirectoryPath = "~/Pictures/Shots"
            $0.autoDismissOverlay = true
        }
        let data = try JSONEncoder().encode(settings)
        let decoded = try JSONDecoder().decode(AppSettings.self, from: data)
        XCTAssertEqual(decoded, settings)
    }

    func testDecodingUnknownFieldsFallsBackToDefaults() throws {
        // Simulates a future version writing fields this version doesn't know,
        // or a corrupt blob: decoding must not crash the app's settings load.
        let store = UserDefaultsSettingsStore(
            defaults: makeIsolatedDefaults(), key: "settings")
        XCTAssertEqual(store.load(), .default)
    }

    func testLegacySaveToDiskKeyIsNotMigrated() throws {
        // 0.3 stored `saveToDisk`; manual save is now the default, so the old
        // key must not silently re-enable auto-save.
        let blob = Data(#"{"saveToDisk": true}"#.utf8)
        let decoded = try JSONDecoder().decode(AppSettings.self, from: blob)
        XCTAssertFalse(decoded.autoSaveCaptures)
    }

    func testResolvedSaveDirectoryExpandsTilde() {
        let settings = AppSettings.default.with { $0.saveDirectoryPath = "~/Desktop" }
        XCTAssertFalse(settings.resolvedSaveDirectory.path.contains("~"))
        XCTAssertTrue(settings.resolvedSaveDirectory.path.hasSuffix("/Desktop"))
    }

    // MARK: - Store

    func testStoreRoundTrip() throws {
        let defaults = makeIsolatedDefaults()
        let store = UserDefaultsSettingsStore(defaults: defaults, key: "settings")
        let settings = AppSettings.default.with { $0.playSound = false }
        try store.save(settings)
        XCTAssertEqual(store.load(), settings)
    }

    func testStoreLoadWithCorruptDataReturnsDefaults() {
        let defaults = makeIsolatedDefaults()
        defaults.set(Data("not json".utf8), forKey: "settings")
        let store = UserDefaultsSettingsStore(defaults: defaults, key: "settings")
        XCTAssertEqual(store.load(), .default)
    }

    private func makeIsolatedDefaults() -> UserDefaults {
        let suite = "test-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defaults.removePersistentDomain(forName: suite)
        return defaults
    }
}

final class ImageFormatTests: XCTestCase {

    func testFileExtensions() {
        XCTAssertEqual(ImageFormat.png.fileExtension, "png")
        XCTAssertEqual(ImageFormat.jpeg(quality: 0.9).fileExtension, "jpg")
    }

    func testJPEGQualityClampedInsteadOfTrusted() {
        XCTAssertEqual(ImageFormat.jpeg(quality: 7).normalizedQuality, 1.0)
        XCTAssertEqual(ImageFormat.jpeg(quality: -3).normalizedQuality, 0.0)
        XCTAssertEqual(ImageFormat.jpeg(quality: 0.5).normalizedQuality, 0.5)
    }

    func testCodableRoundTrip() throws {
        for format in [ImageFormat.png, .jpeg(quality: 0.75)] {
            let data = try JSONEncoder().encode(format)
            let decoded = try JSONDecoder().decode(ImageFormat.self, from: data)
            XCTAssertEqual(decoded, format)
        }
    }

    func testEncodeProducesDecodableImageData() throws {
        let image = try makeTestImage(width: 32, height: 16)
        for format in [ImageFormat.png, .jpeg(quality: 0.9)] {
            let data = try ImageEncoder.encode(image, as: format)
            XCTAssertFalse(data.isEmpty)
            let decoded = try XCTUnwrap(decodeImage(data))
            XCTAssertEqual(decoded.width, 32)
            XCTAssertEqual(decoded.height, 16)
        }
    }

    // A 2x capture must carry 144 DPI so Preview/Finder show it at natural
    // size instead of doubling it (Apple's screencapture does the same).
    func testRetinaCaptureEmbedsScaledDPI() throws {
        let image = try makeTestImage(width: 32, height: 16)
        for format in [ImageFormat.png, .jpeg(quality: 0.9)] {
            let data = try ImageEncoder.encode(image, as: format, scale: 2)
            let dpi = try XCTUnwrap(readDPI(data))
            XCTAssertEqual(dpi, 144, accuracy: 0.5)
        }
    }

    func testDefaultScaleEmbeds72DPI() throws {
        let image = try makeTestImage(width: 32, height: 16)
        let data = try ImageEncoder.encode(image, as: .png)
        let dpi = try XCTUnwrap(readDPI(data))
        XCTAssertEqual(dpi, 72, accuracy: 0.5)
    }

    private func readDPI(_ data: Data) -> Double? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil)
                as? [CFString: Any]
        else {
            return nil
        }
        return properties[kCGImagePropertyDPIWidth] as? Double
    }

    private func makeTestImage(width: Int, height: Int) throws -> CGImage {
        let context = try XCTUnwrap(CGContext(
            data: nil, width: width, height: height,
            bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpace(name: CGColorSpace.sRGB)!,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        context.setFillColor(CGColor(red: 1, green: 0, blue: 0, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        return try XCTUnwrap(context.makeImage())
    }

    private func decodeImage(_ data: Data) -> CGImage? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else {
            return nil
        }
        return CGImageSourceCreateImageAtIndex(source, 0, nil)
    }
}
