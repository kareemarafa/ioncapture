import AppKit

if CommandLine.arguments.contains("--check-permission") {
    // Preflight only — never triggers a prompt. For scripting/polling.
    print(CGPreflightScreenCaptureAccess() ? "GRANTED" : "NOT_GRANTED")
    exit(CGPreflightScreenCaptureAccess() ? 0 : 2)
}

if CommandLine.arguments.contains("--selftest") {
    Task { await SelfTest.run() }
    RunLoop.main.run()
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.run()
