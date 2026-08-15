import Foundation
import IonCaptureCore

/// Persists recent-capture history and the last area selection in UserDefaults.
/// Wraps the immutable Core types; every update stores a new value.
@MainActor
final class HistoryStore {

    private enum Keys {
        static let history = "ioncapture.history"
        static let lastArea = "ioncapture.lastArea"
    }

    private let defaults: UserDefaults
    private(set) var history: CaptureHistory
    private(set) var lastAreaSelection: LastAreaSelection?

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        if let data = defaults.data(forKey: Keys.history),
           let stored = try? JSONDecoder().decode(CaptureHistory.self, from: data) {
            self.history = stored.pruned { FileManager.default.fileExists(atPath: $0.path) }
        } else {
            self.history = CaptureHistory()
        }
        if let data = defaults.data(forKey: Keys.lastArea),
           let stored = try? JSONDecoder().decode(LastAreaSelection.self, from: data) {
            self.lastAreaSelection = stored
        }
    }

    func recordCapture(at url: URL) {
        history = history.adding(url)
        if let data = try? JSONEncoder().encode(history) {
            defaults.set(data, forKey: Keys.history)
        }
    }

    func recordAreaSelection(_ selection: LastAreaSelection) {
        lastAreaSelection = selection
        if let data = try? JSONEncoder().encode(selection) {
            defaults.set(data, forKey: Keys.lastArea)
        }
    }

    /// History with dead files dropped (also persists the pruned result).
    func prunedHistory() -> CaptureHistory {
        let pruned = history.pruned { FileManager.default.fileExists(atPath: $0.path) }
        if pruned != history {
            history = pruned
            if let data = try? JSONEncoder().encode(pruned) {
                defaults.set(data, forKey: Keys.history)
            }
        }
        return pruned
    }
}
