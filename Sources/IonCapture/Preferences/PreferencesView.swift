import SwiftUI

/// The preferences window: sections in a sidebar, settings beside it.
struct PreferencesView: View {
    static let size = CGSize(width: 720, height: 520)
    private static let sidebarWidth: CGFloat = 190
    /// Leaves room for the window buttons, which float over the sidebar.
    static let titleBarHeight: CGFloat = 52

    let model: SettingsModel
    let updates: UpdateController
    @State private var selection = PreferencesPane.general

    var body: some View {
        HStack(spacing: 0) {
            PreferencesSidebar(selection: $selection, updates: updates)
                .frame(width: Self.sidebarWidth)
            Divider()
            VStack(alignment: .leading, spacing: 0) {
                Text(selection.title)
                    .font(.title2.weight(.semibold))
                    .padding(.horizontal, 20)
                    .frame(height: Self.titleBarHeight)
                    .accessibilityAddTraits(.isHeader)
                pane
                    .formStyle(.grouped)
                    .scrollContentBackground(.hidden)
                    // Grouped forms start with more space than the title needs.
                    .padding(.top, -12)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
        .frame(width: Self.size.width, height: Self.size.height)
    }

    @ViewBuilder private var pane: some View {
        switch selection {
        case .general: GeneralPane(model: model)
        case .capture: CapturePane(model: model)
        case .saving: SavingPane(model: model)
        case .shortcuts: ShortcutsPane()
        case .about: AboutPane(updates: updates)
        }
    }
}
