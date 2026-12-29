/// The app version as shown to people, e.g. "Version 0.5.0 (8)".
public enum AppVersion {

    public static func label(for infoDictionary: [String: Any]) -> String {
        guard let version = infoDictionary["CFBundleShortVersionString"] as? String
        else { return "Development build" }
        guard let build = infoDictionary["CFBundleVersion"] as? String
        else { return "Version \(version)" }
        return "Version \(version) (\(build))"
    }
}
