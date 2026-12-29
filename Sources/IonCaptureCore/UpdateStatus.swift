/// What the updater has found, as shown in the menu bar menu.
public enum UpdateStatus: Equatable, Sendable {
    case idle
    /// Found by a background check; the user has not looked at it yet.
    case available(version: String)
    /// Downloaded and verified. Installs on quit, or right away on request.
    case readyToInstall(version: String)

    public var menuTitle: String {
        switch self {
        case .idle: "Check for Updates…"
        case .available(let version): "Update to IonCapture \(version)…"
        case .readyToInstall(let version): "Restart to Update to \(version)"
        }
    }
}
