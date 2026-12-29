import KeyboardShortcuts
import SwiftUI

struct ShortcutsPane: View {
    var body: some View {
        Form {
            Section {
                KeyboardShortcuts.Recorder("All-In-One Capture", name: .allInOne)
                KeyboardShortcuts.Recorder("Capture Area", name: .captureArea)
                KeyboardShortcuts.Recorder("Capture Window", name: .captureWindow)
                KeyboardShortcuts.Recorder("Capture Fullscreen", name: .captureFullscreen)
                KeyboardShortcuts.Recorder("Capture Previous Area", name: .capturePreviousArea)
                KeyboardShortcuts.Recorder("Scrolling Capture", name: .captureScrolling)
                KeyboardShortcuts.Recorder("Copy Text (OCR)", name: .captureText)
            } footer: {
                Text("Shortcuts work in every app. Click one to record a new combination.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }
}
