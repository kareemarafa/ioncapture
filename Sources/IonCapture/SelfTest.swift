import AppKit
import IonCaptureCore
import ScreenCaptureKit

/// Headless end-to-end check, run with `IonCapture --selftest`.
/// Exercises the real ScreenCaptureKit path under the app's own TCC identity:
/// fullscreen + area capture of the main display, PNG-encoded to /tmp.
/// Exit codes: 0 = pass, 2 = Screen Recording permission missing, 1 = failure.
@MainActor
enum SelfTest {

    static func run() async -> Never {
        print("IonCapture self-test")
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

        // Per-user 0700 temp dir + atomic writes: a fixed path in shared /tmp
        // would be a symlink-following overwrite primitive (CWE-59).
        let outputDir = FileManager.default.temporaryDirectory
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

            print("RESULT: PASS")
            exit(0)
        } catch {
            print("RESULT: FAIL — \(error)")
            exit(1)
        }
    }
}
