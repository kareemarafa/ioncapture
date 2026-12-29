/// The sections of the preferences window, in sidebar order.
enum PreferencesPane: CaseIterable, Identifiable {
    case general, capture, saving, shortcuts, about

    var id: Self { self }

    var title: String {
        switch self {
        case .general: "General"
        case .capture: "Capture"
        case .saving: "Saving"
        case .shortcuts: "Shortcuts"
        case .about: "About"
        }
    }

    var symbol: String {
        switch self {
        case .general: "gearshape"
        case .capture: "camera.viewfinder"
        case .saving: "folder"
        case .shortcuts: "command"
        case .about: "info.circle"
        }
    }
}
