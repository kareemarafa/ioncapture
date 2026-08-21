import AppKit
import IonCaptureCore
import ScreenCaptureKit

/// Headless end-to-end check, run with `IonCapture --selftest`.
/// Exercises the real ScreenCaptureKit path under the app's own TCC identity:
/// fullscreen + area capture of the main display, PNG-encoded to /tmp.
/// Exit codes: 0 = pass, 2 = Screen Recording permission missing, 1 = failure.
@MainActor
enum SelfTest {

    static func run(editorPipeline: Bool = false) async -> Never {
        print("IonCapture self-test\(editorPipeline ? " (editor pipeline)" : "")")
        print("bundle: \(Bundle.main.bundleIdentifier ?? "<none>")")

        guard CGPreflightScreenCaptureAccess() else {
            print("RESULT: PERMISSION_MISSING — requesting Screen Recording access…")
            // Registers the app in the Screen Recording list / shows the prompt.
            _ = try? await SCShareableContent.current
            _ = CGRequestScreenCaptureAccess()
            print("Grant access in System Settings → Privacy & Security → "
                + "Screen & System Audio Recording, then rerun.")
            exit(2)
        }

        let engine = CaptureEngine()
        guard let screen = NSScreen.main else {
            print("RESULT: FAIL — no screen")
            exit(1)
        }
        let scale = screen.backingScaleFactor
        let displayID = screen.displayID

        for item in NSScreen.screens {
            print("NSScreen: \(item.localizedName) id=\(item.displayID) "
                + "frame=\(item.frame) scale=\(item.backingScaleFactor)")
        }
        do {
            let content = try await SCShareableContent.excludingDesktopWindows(
                false, onScreenWindowsOnly: true)
            for display in content.displays {
                print("SCDisplay: id=\(display.displayID) frame=\(display.frame)")
            }
        } catch {
            print("SCShareableContent error: \(error)")
        }
        print("using displayID=\(displayID)")

        // Per-user 0700 temp dir + atomic writes: a fixed path in shared /tmp
        // would be a symlink-following overwrite primitive (CWE-59).
        let outputDir = FileManager.default.temporaryDirectory

        if editorPipeline {
            await runEditorPipeline(
                engine: engine, displayID: displayID, scale: scale,
                outputDir: outputDir)
        }
        do {
            let full = try await engine.captureDisplay(
                displayID: displayID, scale: scale, showsCursor: false)
            let fullURL = outputDir.appendingPathComponent("ioncapture-selftest-full.png")
            try ImageEncoder.encode(full.image, as: .png, scale: scale)
                .write(to: fullURL, options: .atomic)
            print("fullscreen: \(full.image.width)x\(full.image.height)px -> \(fullURL.path)")

            let expectedWidth = Int(screen.frame.width * scale)
            let expectedHeight = Int(screen.frame.height * scale)
            guard full.image.width == expectedWidth,
                  full.image.height == expectedHeight
            else {
                print("RESULT: FAIL — expected \(expectedWidth)x\(expectedHeight)px")
                exit(1)
            }

            let areaRect = CGRect(x: 50, y: 50, width: 120, height: 90)
            let area = try await engine.captureArea(
                globalRect: areaRect, displayID: displayID, scale: scale)
            let areaURL = outputDir.appendingPathComponent("ioncapture-selftest-area.png")
            try ImageEncoder.encode(area.image, as: .png, scale: scale)
                .write(to: areaURL, options: .atomic)
            print("area: \(area.image.width)x\(area.image.height)px -> \(areaURL.path)")

            guard area.image.width == Int(120 * scale),
                  area.image.height == Int(90 * scale)
            else {
                print("RESULT: FAIL — area expected \(Int(120 * scale))x\(Int(90 * scale))px")
                exit(1)
            }

            let padded = ImagePadder.padded(area.image, scale: scale, enabled: true)
            let paddedURL = outputDir.appendingPathComponent("ioncapture-selftest-padded.png")
            try ImageEncoder.encode(padded, as: .png, scale: scale)
                .write(to: paddedURL, options: .atomic)
            print("padded: \(padded.width)x\(padded.height)px -> \(paddedURL.path)")

            print("RESULT: PASS")
            exit(0)
        } catch {
            print("RESULT: FAIL — \(error)")
            exit(1)
        }
    }

    /// Renders known text into a bitmap and verifies on-device OCR reads it.
    static func runOCRProbe() async -> Never {
        let width = 600
        let height = 120
        guard let context = CGContext(
            data: nil, width: width, height: height,
            bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpace(name: CGColorSpace.sRGB)!,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else {
            print("RESULT: FAIL — no context")
            exit(1)
        }
        context.setFillColor(CGColor(gray: 1, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        let previous = NSGraphicsContext.current
        NSGraphicsContext.current = NSGraphicsContext(
            cgContext: context, flipped: false)
        NSAttributedString(
            string: "IonCapture OCR 12345",
            attributes: [
                .font: NSFont.systemFont(ofSize: 40, weight: .semibold),
                .foregroundColor: NSColor.black,
            ]).draw(at: CGPoint(x: 30, y: 40))
        NSGraphicsContext.current = previous
        guard let image = context.makeImage() else {
            print("RESULT: FAIL — no image")
            exit(1)
        }

        do {
            let text = try await TextRecognizer.recognizeText(in: image)
            print("ocr: \(text)")
            // "IonCapture" is deliberately not asserted: capital-I and
            // lowercase-l are pixel-identical in the system font.
            guard text.contains("OCR 12345") else {
                print("RESULT: FAIL — expected text not recognized")
                exit(1)
            }
            print("RESULT: PASS")
            exit(0)
        } catch {
            print("RESULT: FAIL — \(error)")
            exit(1)
        }
    }

    /// Verifies the editor's flatten -> clipboard pipeline on a scratch
    /// pasteboard (never touches the user's real clipboard).
    static func runClipboardProbe() async -> Never {
        guard CGPreflightScreenCaptureAccess() else {
            print("RESULT: PERMISSION_MISSING")
            exit(2)
        }
        let engine = CaptureEngine()
        guard let screen = NSScreen.main else {
            print("RESULT: FAIL — no screen")
            exit(1)
        }
        do {
            let base = try await engine.captureArea(
                globalRect: CGRect(x: 60, y: 60, width: 300, height: 200),
                displayID: screen.displayID, scale: screen.backingScaleFactor)
            let state = EditorState().adding(Annotation(
                kind: .arrow, start: CGPoint(x: 20, y: 20),
                end: CGPoint(x: 200, y: 150),
                style: AnnotationStyle(color: .red, lineWidth: 4)))
            let flattened = AnnotationRenderer.flatten(
                baseImage: base.image, state: state, scale: base.scale)

            let scratch = NSPasteboard(name: NSPasteboard.Name("ioncapture-probe"))
            PasteboardWriter.copy(
                image: flattened, scale: base.scale, to: scratch)

            let types = (scratch.pasteboardItems ?? [])
                .map { $0.types.map(\.rawValue).joined(separator: ",") }
                .joined(separator: " | ")
            let pngBytes = scratch.data(forType: .png)?.count ?? 0
            print("pasteboard items: \(types)")
            print("png bytes: \(pngBytes)")

            guard pngBytes > 1000 else {
                scratch.releaseGlobally()
                print("RESULT: FAIL — png data missing/too small")
                exit(1)
            }

            // Copy WITH a file URL must still be a single pasteboard item;
            // a second item makes paste targets insert the image twice.
            let fileURL = FileManager.default.temporaryDirectory
                .appendingPathComponent("ioncapture-probe.png")
            try ImageEncoder.encode(flattened, as: .png, scale: base.scale)
                .write(to: fileURL)
            defer { try? FileManager.default.removeItem(at: fileURL) }
            PasteboardWriter.copy(
                image: flattened, scale: base.scale, fileURL: fileURL,
                to: scratch)
            let itemCount = scratch.pasteboardItems?.count ?? 0
            let hasFileURL = scratch.pasteboardItems?.first?.types
                .contains(.fileURL) ?? false
            print("with fileURL — items: \(itemCount), file-url type: \(hasFileURL)")
            scratch.releaseGlobally()

            guard itemCount == 1, hasFileURL else {
                print("RESULT: FAIL — fileURL copy must be one item carrying public.file-url")
                exit(1)
            }
            print("RESULT: PASS")
            exit(0)
        } catch {
            print("RESULT: FAIL — \(error)")
            exit(1)
        }
    }

    /// Renders one of every annotation kind through the real flatten path
    /// over a live capture, applies a crop, and checks the output geometry.
    private static func runEditorPipeline(
        engine: CaptureEngine,
        displayID: CGDirectDisplayID,
        scale: CGFloat,
        outputDir: URL
    ) async -> Never {
        do {
            let base = try await engine.captureArea(
                globalRect: CGRect(x: 40, y: 40, width: 800, height: 500),
                displayID: displayID, scale: scale)

            let style = AnnotationStyle(color: .red, lineWidth: 4)
            var pen = Annotation(
                kind: .pen, start: .zero, end: .zero,
                style: AnnotationStyle(color: .purple, lineWidth: 4))
            pen.points = stride(from: CGFloat(0), through: 200, by: 10)
                .map { offset in
                    CGPoint(x: 60 + offset, y: 400 + 30 * sin(offset / 20))
                }
            var highlight = Annotation(
                kind: .highlighter, start: .zero, end: .zero,
                style: AnnotationStyle(color: .yellow, lineWidth: 5))
            highlight.points = [CGPoint(x: 320, y: 90), CGPoint(x: 560, y: 90)]
            var text = Annotation(
                kind: .text, start: CGPoint(x: 330, y: 300),
                end: CGPoint(x: 560, y: 340),
                style: AnnotationStyle(color: .white, lineWidth: 4, fontSize: 28))
            text.text = "IonCapture editor"
            var counter = Annotation(
                kind: .counter, start: CGPoint(x: 620, y: 400),
                end: CGPoint(x: 620, y: 400),
                style: AnnotationStyle(color: .blue, lineWidth: 4))
            counter.number = 1

            var curvedArrow = Annotation(
                kind: .arrow, start: CGPoint(x: 80, y: 300),
                end: CGPoint(x: 260, y: 380),
                style: AnnotationStyle(color: .green, lineWidth: 4))
            curvedArrow.style.arrowCurved = true
            var boxedText = Annotation(
                kind: .text, start: CGPoint(x: 330, y: 360),
                end: CGPoint(x: 520, y: 400),
                style: AnnotationStyle(color: .yellow, lineWidth: 4, fontSize: 22))
            boxedText.text = "boxed style"
            boxedText.style.textStyle = .boxed

            let state = EditorState()
                .adding(Annotation(
                    kind: .spotlight, start: CGPoint(x: 40, y: 40),
                    end: CGPoint(x: 500, y: 420), style: style))
                // Overlaps the first: the intersection must stay revealed
                // (spotlight overlap regression, review finding).
                .adding(Annotation(
                    kind: .spotlight, start: CGPoint(x: 400, y: 200),
                    end: CGPoint(x: 720, y: 430), style: style))
                .adding(Annotation(
                    kind: .arrow, start: CGPoint(x: 80, y: 80),
                    end: CGPoint(x: 240, y: 200), style: style))
                .adding(curvedArrow)
                .adding(Annotation(
                    kind: .line, start: CGPoint(x: 80, y: 240),
                    end: CGPoint(x: 240, y: 240),
                    style: AnnotationStyle(color: .green, lineWidth: 4)))
                .adding(Annotation(
                    kind: .rectangle, start: CGPoint(x: 300, y: 60),
                    end: CGPoint(x: 580, y: 160),
                    style: AnnotationStyle(color: .blue, lineWidth: 4)))
                .adding(Annotation(
                    kind: .filledRectangle, start: CGPoint(x: 490, y: 180),
                    end: CGPoint(x: 580, y: 260),
                    style: AnnotationStyle(color: .purple, lineWidth: 4)))
                .adding(Annotation(
                    kind: .ellipse, start: CGPoint(x: 300, y: 180),
                    end: CGPoint(x: 460, y: 280),
                    style: AnnotationStyle(color: .orange, lineWidth: 4)))
                .adding(pen)
                .adding(highlight)
                .adding(text)
                .adding(boxedText)
                .adding(counter)
                .adding(Annotation(
                    kind: .blur, start: CGPoint(x: 600, y: 60),
                    end: CGPoint(x: 760, y: 180), style: style))
                .adding(Annotation(
                    kind: .gaussianBlur, start: CGPoint(x: 600, y: 280),
                    end: CGPoint(x: 760, y: 400), style: style))
                .withCrop(CGRect(x: 20, y: 20, width: 740, height: 440))
                .withBackground(EditorBackground(
                    fill: .gradient(
                        top: AnnotationColor(red: 0.35, green: 0.30, blue: 0.90),
                        bottom: AnnotationColor(red: 0.15, green: 0.55, blue: 0.95)),
                    padding: 30, shadow: true, aspect: nil))

            let flattened = AnnotationRenderer.flatten(
                baseImage: base.image, state: state, scale: scale)
            let url = outputDir.appendingPathComponent("ioncapture-selftest-editor.png")
            try ImageEncoder.encode(flattened, as: .png, scale: scale)
                .write(to: url, options: .atomic)
            print("editor: \(flattened.width)x\(flattened.height)px -> \(url.path)")

            // 740x440 crop + 30pt background padding per side.
            let expected = (Int(800 * scale), Int(500 * scale))
            guard flattened.width == expected.0, flattened.height == expected.1 else {
                print("RESULT: FAIL — expected \(expected), "
                    + "got (\(flattened.width), \(flattened.height))")
                exit(1)
            }
            print("RESULT: PASS")
            exit(0)
        } catch {
            print("RESULT: FAIL — \(error)")
            exit(1)
        }
    }
}
