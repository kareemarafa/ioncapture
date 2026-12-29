import AppKit
import IonCaptureCore
import SwiftUI

struct AboutPane: View {
    let updates: UpdateController

    private static let repository = URL(
        string: "https://github.com/kareemarafa/ioncapture")!

    var body: some View {
        Form {
            Section {
                HStack(spacing: 16) {
                    Image(nsImage: NSApp.applicationIconImage)
                        .resizable()
                        .frame(width: 72, height: 72)
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 3) {
                        Text("IonCapture").font(.title2.weight(.semibold))
                        Text(AppVersion.label(for: Bundle.main.infoDictionary ?? [:]))
                            .foregroundStyle(.secondary)
                            .textSelection(.enabled)
                        Text("Your captures never leave your Mac.")
                            .foregroundStyle(.secondary)
                    }
                }
                .padding(.vertical, 4)
            }

            UpdateSettingsSection(updates: updates)

            Section {
                Link("Release Notes", destination: Self.repository.appending(path: "releases"))
                Link("Source Code", destination: Self.repository)
                Link("Report a Problem", destination: Self.repository.appending(path: "issues"))
            }
        }
    }
}
