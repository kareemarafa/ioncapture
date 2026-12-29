import SwiftUI

/// Update preferences. Hidden in builds that cannot update themselves.
struct UpdateSettingsSection: View {
    let updates: UpdateController

    var body: some View {
        if updates.isAvailable {
            Section("Updates") {
                Toggle("Automatically check for updates", isOn: Binding(
                    get: { updates.checksAutomatically },
                    set: { updates.setChecksAutomatically($0) }))
                Toggle("Automatically install updates", isOn: Binding(
                    get: { updates.installsAutomatically },
                    set: { updates.setInstallsAutomatically($0) }))
                    .disabled(!updates.checksAutomatically)
                Text("Checks GitHub once a day. Your captures are never sent."
                    + (updates.installsAutomatically
                        ? " Updates install when you quit or restart IonCapture."
                        : ""))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Button(updates.status.menuTitle) { updates.performMenuAction() }
            }
        }
    }
}
