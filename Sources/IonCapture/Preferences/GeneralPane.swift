import SwiftUI

struct GeneralPane: View {
    let model: SettingsModel

    var body: some View {
        Form {
            if model.isLaunchAtLoginAvailable {
                Section {
                    Toggle("Launch at login", isOn: Binding(
                        get: { model.launchAtLogin },
                        set: { model.setLaunchAtLogin($0) }))
                }
            }

            Section("After a Capture") {
                Toggle("Copy to clipboard", isOn: model.binding(\.copyToClipboard))
                Toggle("Play sound", isOn: model.binding(\.playSound))
                Toggle("Show notification", isOn: model.binding(\.showNotification))
            }

            Section("Thumbnail") {
                Toggle(isOn: model.binding(\.showQuickAccessOverlay)) {
                    Text("Show floating thumbnail")
                    Text("Drag it into any app, or click it to annotate.")
                }
                if model.settings.showQuickAccessOverlay {
                    Toggle(isOn: model.binding(\.autoDismissOverlay)) {
                        Text("Dismiss automatically")
                        Text("Otherwise it stays until you close it, drag it out, or act on it.")
                    }
                    if model.settings.autoDismissOverlay {
                        Slider(
                            value: model.binding(\.overlayDismissSeconds),
                            in: 2...20, step: 1
                        ) {
                            Text("After \(Int(model.settings.overlayDismissSeconds)) seconds")
                        }
                    }
                }
            }
        }
    }
}
