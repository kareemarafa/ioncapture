import SwiftUI

/// Update preferences. Hidden in builds that cannot update themselves.
struct UpdateSettingsSection: View {
    let updates: UpdateController

    var body: some View {
        if updates.isAvailable {
            Section("Updates") {
                Toggle(isOn: Binding(
                    get: { updates.checksAutomatically },
                    set: { updates.setChecksAutomatically($0) })
                ) {
                    Text("Check automatically")
                    Text("Contacts GitHub once a day. Your captures are never sent.")
                }
                Toggle(isOn: Binding(
                    get: { updates.installsAutomatically },
                    set: { updates.setInstallsAutomatically($0) })
                ) {
                    Text("Install automatically")
                    Text("Updates install when you quit or restart IonCapture.")
                }
                .disabled(!updates.checksAutomatically)
                Button(updates.status.menuTitle) { updates.performMenuAction() }
            }
        }
    }
}
