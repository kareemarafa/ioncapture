import IonCaptureCore
import SwiftUI

/// Section list, with the app version always in view at the bottom.
struct PreferencesSidebar: View {
    @Binding var selection: PreferencesPane
    let updates: UpdateController

    var body: some View {
        List(selection: Binding(
            get: { selection },
            // Clicking empty space clears a list selection; keep the section.
            set: { selection = $0 ?? selection }
        ) as Binding<PreferencesPane?>) {
            ForEach(PreferencesPane.allCases) { pane in
                Label(pane.title, systemImage: pane.symbol)
                    .tag(pane)
                    .listItemTint(.monochrome)
            }
        }
        .listStyle(.sidebar)
        .scrollDisabled(true)
        .safeAreaInset(edge: .top, spacing: 0) {
            Color.clear.frame(height: PreferencesView.titleBarHeight - 10)
        }
        .safeAreaInset(edge: .bottom, spacing: 0) { versionButton }
    }

    private var versionButton: some View {
        Button { selection = .about } label: {
            VStack(alignment: .leading, spacing: 2) {
                if updates.status != .idle {
                    Text("Update available").fontWeight(.medium)
                }
                Text(AppVersion.label(for: Bundle.main.infoDictionary ?? [:]))
                    .foregroundStyle(.secondary)
            }
            .font(.caption)
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .padding(.horizontal, 18)
        .padding(.vertical, 14)
        .help("About IonCapture and updates")
    }
}
