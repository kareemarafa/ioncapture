import Foundation

/// Immutable snapshot of every user preference. Modify via `with(_:)`, which
/// returns a new copy — instances are never mutated in place.
public struct AppSettings: Equatable, Codable, Sendable {
    public var saveDirectoryPath: String
    public var format: ImageFormat
    public var filenameTemplate: String
    /// Save every capture to the save folder immediately. Off (default):
    /// captures stay in a temp folder until saved from the thumbnail, and
    /// dragging the thumbnail out only exports — it never saves.
    public var autoSaveCaptures: Bool
    public var copyToClipboard: Bool
    public var showQuickAccessOverlay: Bool
    /// Off by default: the thumbnail stays until the user closes it.
    public var autoDismissOverlay: Bool
    public var overlayDismissSeconds: Double
    public var playSound: Bool
    public var showNotification: Bool
    public var captureAllDisplays: Bool
    public var showCursorInFullscreen: Bool
    public var downscaleRetina: Bool
    /// White space + drop shadow around every capture (CleanShot-style frame).
    public var padCaptures: Bool
    /// Freeze the screen while selecting an area (also enables the loupe).
    public var freezeScreenDuringSelection: Bool
    public var windowCaptureShadow: Bool
    public var windowCapturePadding: Double
    public var windowCaptureBackground: PadBackground
    /// Self-timer applied to every capture mode (0 = off).
    public var timerSeconds: Double

    public static let `default` = AppSettings(
        saveDirectoryPath: "~/Desktop",
        format: .png,
        filenameTemplate: FilenameTemplate.defaultTemplate,
        autoSaveCaptures: false,
        copyToClipboard: true,
        showQuickAccessOverlay: true,
        autoDismissOverlay: false,
        overlayDismissSeconds: 6,
        playSound: true,
        showNotification: true,
        captureAllDisplays: false,
        showCursorInFullscreen: false,
        downscaleRetina: false,
        padCaptures: false,
        freezeScreenDuringSelection: true,
        windowCaptureShadow: true,
        windowCapturePadding: 0,
        windowCaptureBackground: .clear,
        timerSeconds: 0)

    /// Returns a copy with the changes applied by `configure`; `self` is untouched.
    public func with(_ configure: (inout AppSettings) -> Void) -> AppSettings {
        var copy = self
        configure(&copy)
        return copy
    }

    /// Save directory with `~` expanded to the user's home.
    public var resolvedSaveDirectory: URL {
        URL(fileURLWithPath: (saveDirectoryPath as NSString).expandingTildeInPath,
            isDirectory: true)
    }

    // Decode leniently so a settings blob written by a newer version (or a
    // corrupt one) degrades field-by-field to defaults instead of failing.
    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let defaults = AppSettings.default
        saveDirectoryPath = (try? container.decode(String.self, forKey: .saveDirectoryPath))
            ?? defaults.saveDirectoryPath
        format = (try? container.decode(ImageFormat.self, forKey: .format))
            ?? defaults.format
        filenameTemplate = (try? container.decode(String.self, forKey: .filenameTemplate))
            ?? defaults.filenameTemplate
        autoSaveCaptures = (try? container.decode(Bool.self, forKey: .autoSaveCaptures))
            ?? defaults.autoSaveCaptures
        copyToClipboard = (try? container.decode(Bool.self, forKey: .copyToClipboard))
            ?? defaults.copyToClipboard
        showQuickAccessOverlay = (try? container.decode(Bool.self, forKey: .showQuickAccessOverlay))
            ?? defaults.showQuickAccessOverlay
        autoDismissOverlay = (try? container.decode(Bool.self, forKey: .autoDismissOverlay))
            ?? defaults.autoDismissOverlay
        overlayDismissSeconds = (try? container.decode(Double.self, forKey: .overlayDismissSeconds))
            ?? defaults.overlayDismissSeconds
        playSound = (try? container.decode(Bool.self, forKey: .playSound))
            ?? defaults.playSound
        showNotification = (try? container.decode(Bool.self, forKey: .showNotification))
            ?? defaults.showNotification
        captureAllDisplays = (try? container.decode(Bool.self, forKey: .captureAllDisplays))
            ?? defaults.captureAllDisplays
        showCursorInFullscreen = (try? container.decode(Bool.self, forKey: .showCursorInFullscreen))
            ?? defaults.showCursorInFullscreen
        downscaleRetina = (try? container.decode(Bool.self, forKey: .downscaleRetina))
            ?? defaults.downscaleRetina
        padCaptures = (try? container.decode(Bool.self, forKey: .padCaptures))
            ?? defaults.padCaptures
        freezeScreenDuringSelection = (try? container.decode(
            Bool.self, forKey: .freezeScreenDuringSelection))
            ?? defaults.freezeScreenDuringSelection
        windowCaptureShadow = (try? container.decode(
            Bool.self, forKey: .windowCaptureShadow))
            ?? defaults.windowCaptureShadow
        windowCapturePadding = (try? container.decode(
            Double.self, forKey: .windowCapturePadding))
            ?? defaults.windowCapturePadding
        windowCaptureBackground = (try? container.decode(
            PadBackground.self, forKey: .windowCaptureBackground))
            ?? defaults.windowCaptureBackground
        timerSeconds = (try? container.decode(Double.self, forKey: .timerSeconds))
            ?? defaults.timerSeconds
    }

    public init(
        saveDirectoryPath: String,
        format: ImageFormat,
        filenameTemplate: String,
        autoSaveCaptures: Bool,
        copyToClipboard: Bool,
        showQuickAccessOverlay: Bool,
        autoDismissOverlay: Bool,
        overlayDismissSeconds: Double,
        playSound: Bool,
        showNotification: Bool,
        captureAllDisplays: Bool,
        showCursorInFullscreen: Bool,
        downscaleRetina: Bool,
        padCaptures: Bool,
        freezeScreenDuringSelection: Bool = true,
        windowCaptureShadow: Bool = true,
        windowCapturePadding: Double = 0,
        windowCaptureBackground: PadBackground = .clear,
        timerSeconds: Double = 0
    ) {
        self.saveDirectoryPath = saveDirectoryPath
        self.format = format
        self.filenameTemplate = filenameTemplate
        self.autoSaveCaptures = autoSaveCaptures
        self.copyToClipboard = copyToClipboard
        self.showQuickAccessOverlay = showQuickAccessOverlay
        self.autoDismissOverlay = autoDismissOverlay
        self.overlayDismissSeconds = overlayDismissSeconds
        self.playSound = playSound
        self.showNotification = showNotification
        self.captureAllDisplays = captureAllDisplays
        self.showCursorInFullscreen = showCursorInFullscreen
        self.downscaleRetina = downscaleRetina
        self.padCaptures = padCaptures
        self.freezeScreenDuringSelection = freezeScreenDuringSelection
        self.windowCaptureShadow = windowCaptureShadow
        self.windowCapturePadding = windowCapturePadding
        self.windowCaptureBackground = windowCaptureBackground
        self.timerSeconds = timerSeconds
    }
}

// MARK: - Persistence

public protocol SettingsStore: Sendable {
    func load() -> AppSettings
    func save(_ settings: AppSettings) throws
}

/// UserDefaults-backed store. Load never throws: corrupt or missing data
/// yields `.default` so the app always starts.
public final class UserDefaultsSettingsStore: SettingsStore, @unchecked Sendable {
    private let defaults: UserDefaults
    private let key: String

    public init(defaults: UserDefaults = .standard, key: String = "ioncapture.settings") {
        self.defaults = defaults
        self.key = key
    }

    public func load() -> AppSettings {
        guard let data = defaults.data(forKey: key),
              let settings = try? JSONDecoder().decode(AppSettings.self, from: data)
        else {
            return .default
        }
        return settings
    }

    public func save(_ settings: AppSettings) throws {
        let data = try JSONEncoder().encode(settings)
        defaults.set(data, forKey: key)
    }
}
