import AppKit
import ScreenCaptureKit

if CommandLine.arguments.contains("--check-permission") {
    // Never triggers a prompt. Distinguishes a truly working grant from the
    // stale state where preflight passes but ScreenCaptureKit sees no displays.
    if !CGPreflightScreenCaptureAccess() {
        print("NOT_GRANTED")
        exit(2)
    }
    Task {
        let displayCount = (try? await SCShareableContent.excludingDesktopWindows(
            false, onScreenWindowsOnly: true))?.displays.count ?? 0
        print(displayCount > 0 ? "GRANTED_OK" : "GRANTED_STALE")
        exit(displayCount > 0 ? 0 : 3)
    }
    RunLoop.main.run()
}

if CommandLine.arguments.contains("--selftest-clipboard") {
    Task { await SelfTest.runClipboardProbe() }
    RunLoop.main.run()
}

if CommandLine.arguments.contains("--selftest-ocr") {
    Task { await SelfTest.runOCRProbe() }
    RunLoop.main.run()
}

if CommandLine.arguments.contains("--selftest")
    || CommandLine.arguments.contains("--selftest-editor") {
    let editorPipeline = CommandLine.arguments.contains("--selftest-editor")
    Task { await SelfTest.run(editorPipeline: editorPipeline) }
    RunLoop.main.run()
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.run()
