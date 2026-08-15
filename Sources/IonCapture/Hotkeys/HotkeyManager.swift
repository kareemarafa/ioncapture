import AppKit
import KeyboardShortcuts

extension KeyboardShortcuts.Name {
    static let captureArea = Self(
        "captureArea", default: .init(.a, modifiers: [.control, .shift]))
    static let captureWindow = Self(
        "captureWindow", default: .init(.w, modifiers: [.control, .shift]))
    static let captureFullscreen = Self(
        "captureFullscreen", default: .init(.f, modifiers: [.control, .shift]))
    static let capturePreviousArea = Self(
        "capturePreviousArea", default: .init(.r, modifiers: [.control, .shift]))
    static let captureText = Self(
        "captureText", default: .init(.o, modifiers: [.control, .shift]))
    static let allInOne = Self(
        "allInOne", default: .init(.c, modifiers: [.control, .shift]))
    static let captureScrolling = Self(
        "captureScrolling", default: .init(.l, modifiers: [.control, .shift]))
}

/// Binds global hotkeys (Carbon-backed via the KeyboardShortcuts package)
/// to capture actions. Users customize them in Preferences → Shortcuts.
@MainActor
final class HotkeyManager {

    private let coordinator: CaptureCoordinator

    init(coordinator: CaptureCoordinator) {
        self.coordinator = coordinator

        KeyboardShortcuts.onKeyUp(for: .captureArea) { [weak coordinator] in
            coordinator?.captureArea()
        }
        KeyboardShortcuts.onKeyUp(for: .captureWindow) { [weak coordinator] in
            coordinator?.captureWindow()
        }
        KeyboardShortcuts.onKeyUp(for: .captureFullscreen) { [weak coordinator] in
            coordinator?.captureFullscreen()
        }
        KeyboardShortcuts.onKeyUp(for: .capturePreviousArea) { [weak coordinator] in
            coordinator?.capturePreviousArea()
        }
        KeyboardShortcuts.onKeyUp(for: .captureText) { [weak coordinator] in
            coordinator?.captureText()
        }
        KeyboardShortcuts.onKeyUp(for: .allInOne) { [weak coordinator] in
            coordinator?.captureAllInOne()
        }
        KeyboardShortcuts.onKeyUp(for: .captureScrolling) { [weak coordinator] in
            coordinator?.captureScrolling()
        }
    }
}
