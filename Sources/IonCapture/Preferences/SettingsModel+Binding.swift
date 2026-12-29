import IonCaptureCore
import SwiftUI

extension SettingsModel {
    /// A binding for one setting. Writing replaces the snapshot and saves it.
    func binding<Value>(
        _ keyPath: WritableKeyPath<AppSettings, Value>
    ) -> Binding<Value> {
        Binding(
            get: { self.settings[keyPath: keyPath] },
            set: { newValue in self.update { $0[keyPath: keyPath] = newValue } })
    }
}
