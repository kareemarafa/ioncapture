import IonCaptureCore
import KeyboardShortcuts
import SwiftUI

struct PreferencesView: View {
    let model: SettingsModel
    let updates: UpdateController

    var body: some View {
        TabView {
            GeneralSettingsTab(model: model, updates: updates)
                .tabItem { Label("General", systemImage: "gearshape") }
            ShortcutsSettingsTab()
                .tabItem { Label("Shortcuts", systemImage: "keyboard") }
            AdvancedSettingsTab(model: model)
                .tabItem { Label("Advanced", systemImage: "slider.horizontal.3") }
        }
        .frame(width: 480, height: 420)
    }
}

// MARK: - General

private struct GeneralSettingsTab: View {
    @Bindable var model: SettingsModel
    let updates: UpdateController

    var body: some View {
        Form {
            Section("Save Location") {
                HStack {
                    Text(model.settings.saveDirectoryPath)
                        .lineLimit(1)
                        .truncationMode(.middle)
                        .foregroundStyle(.secondary)
                    Spacer()
                    Button("Choose…") { chooseDirectory() }
                }
            }

            Section("File") {
                Picker("Format", selection: formatBinding) {
                    Text("PNG").tag(FormatChoice.png)
                    Text("JPEG").tag(FormatChoice.jpeg)
                }
                if case .jpeg(let quality) = model.settings.format {
                    Slider(value: jpegQualityBinding(quality), in: 0.3...1.0) {
                        Text("Quality")
                    }
                }
                TextField("Filename", text: filenameBinding)
                Text("Tokens: %y year · %m month · %d day · %H hour · %M minute · %S second")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section("After Capture") {
                Toggle("Automatically save to disk", isOn: binding(\.autoSaveCaptures))
                if !model.settings.autoSaveCaptures {
                    Text("Off: captures are kept temporarily — press Save on "
                        + "the thumbnail to keep one. Dragging it out only "
                        + "exports it to the drop target.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Toggle("Copy to clipboard", isOn: binding(\.copyToClipboard))
                Toggle("Play sound", isOn: binding(\.playSound))
                Toggle("Show notification", isOn: binding(\.showNotification))
            }

            Section("Self-Timer") {
                Picker("Delay before capturing", selection: timerBinding) {
                    Text("Off").tag(0.0)
                    Text("3 seconds").tag(3.0)
                    Text("5 seconds").tag(5.0)
                    Text("10 seconds").tag(10.0)
                }
            }

            if model.isLaunchAtLoginAvailable {
                Section {
                    Toggle("Launch at login", isOn: launchAtLoginBinding)
                }
            }

            UpdateSettingsSection(updates: updates)
        }
        .formStyle(.grouped)
    }

    private enum FormatChoice: Hashable {
        case png
        case jpeg
    }

    private var formatBinding: Binding<FormatChoice> {
        Binding(
            get: {
                if case .jpeg = model.settings.format { .jpeg } else { .png }
            },
            set: { choice in
                model.update {
                    $0.format = choice == .png ? .png : .jpeg(quality: 0.9)
                }
            })
    }

    private func jpegQualityBinding(_ current: Double) -> Binding<Double> {
        Binding(
            get: { current },
            set: { newValue in model.update { $0.format = .jpeg(quality: newValue) } })
    }

    private var filenameBinding: Binding<String> {
        Binding(
            get: { model.settings.filenameTemplate },
            set: { newValue in model.update { $0.filenameTemplate = newValue } })
    }

    private var launchAtLoginBinding: Binding<Bool> {
        Binding(
            get: { model.launchAtLogin },
            set: { model.setLaunchAtLogin($0) })
    }

    private var timerBinding: Binding<Double> {
        Binding(
            get: { model.settings.timerSeconds },
            set: { newValue in model.update { $0.timerSeconds = newValue } })
    }

    private func binding(_ keyPath: WritableKeyPath<AppSettings, Bool>) -> Binding<Bool> {
        Binding(
            get: { model.settings[keyPath: keyPath] },
            set: { newValue in model.update { $0[keyPath: keyPath] = newValue } })
    }

    private func chooseDirectory() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.canCreateDirectories = true
        panel.directoryURL = model.settings.resolvedSaveDirectory
        if panel.runModal() == .OK, let url = panel.url {
            model.update { $0.saveDirectoryPath = url.path }
        }
    }
}

// MARK: - Shortcuts

private struct ShortcutsSettingsTab: View {
    var body: some View {
        Form {
            Section("Global Shortcuts") {
                KeyboardShortcuts.Recorder("Capture Area", name: .captureArea)
                KeyboardShortcuts.Recorder("Capture Window", name: .captureWindow)
                KeyboardShortcuts.Recorder("Capture Fullscreen", name: .captureFullscreen)
                KeyboardShortcuts.Recorder(
                    "Capture Previous Area", name: .capturePreviousArea)
                KeyboardShortcuts.Recorder("Copy Text (OCR)", name: .captureText)
                KeyboardShortcuts.Recorder("All-In-One Capture", name: .allInOne)
                KeyboardShortcuts.Recorder(
                    "Scrolling Capture", name: .captureScrolling)
            }
        }
        .formStyle(.grouped)
    }
}

// MARK: - Advanced

private struct AdvancedSettingsTab: View {
    @Bindable var model: SettingsModel

    var body: some View {
        Form {
            Section("Quick Access Overlay") {
                Toggle("Show floating thumbnail after capture",
                       isOn: binding(\.showQuickAccessOverlay))
                if model.settings.showQuickAccessOverlay {
                    Toggle("Auto-dismiss thumbnail",
                           isOn: binding(\.autoDismissOverlay))
                    Text("Off: the thumbnail stays until you close, drag out, "
                        + "or act on it.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    if model.settings.autoDismissOverlay {
                        Slider(
                            value: dismissBinding, in: 2...20, step: 1
                        ) {
                            Text("Dismiss after \(Int(model.settings.overlayDismissSeconds))s")
                        }
                    }
                }
            }

            Section("Capture") {
                Toggle("Freeze screen while selecting an area",
                       isOn: binding(\.freezeScreenDuringSelection))
                Text("Also shows a magnifier loupe for pixel-precise selection.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Toggle("Fullscreen captures every display",
                       isOn: binding(\.captureAllDisplays))
                Toggle("Show mouse cursor in fullscreen captures",
                       isOn: binding(\.showCursorInFullscreen))
                Toggle("Downscale Retina captures to 1x",
                       isOn: binding(\.downscaleRetina))
                Toggle("Add space around captures",
                       isOn: binding(\.padCaptures))
                if model.settings.padCaptures {
                    Text("30 px of white space on every side, "
                        + "with a drop shadow under the capture.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            Section("Window Capture") {
                Toggle("Add drop shadow", isOn: binding(\.windowCaptureShadow))
                Picker("Extra padding", selection: windowPaddingBinding) {
                    Text("None").tag(0.0)
                    Text("15").tag(15.0)
                    Text("30").tag(30.0)
                    Text("60").tag(60.0)
                }
                Picker("Background", selection: windowBackgroundBinding) {
                    Text("Transparent").tag(PadBackground.clear)
                    Text("White").tag(PadBackground.white)
                    Text("Black").tag(PadBackground.black)
                }
                Text("Transparent needs PNG format; JPEG falls back to white.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
    }

    private var dismissBinding: Binding<Double> {
        Binding(
            get: { model.settings.overlayDismissSeconds },
            set: { newValue in model.update { $0.overlayDismissSeconds = newValue } })
    }

    private var windowPaddingBinding: Binding<Double> {
        Binding(
            get: { model.settings.windowCapturePadding },
            set: { newValue in model.update { $0.windowCapturePadding = newValue } })
    }

    private var windowBackgroundBinding: Binding<PadBackground> {
        Binding(
            get: { model.settings.windowCaptureBackground },
            set: { newValue in
                model.update { $0.windowCaptureBackground = newValue }
            })
    }

    private func binding(_ keyPath: WritableKeyPath<AppSettings, Bool>) -> Binding<Bool> {
        Binding(
            get: { model.settings[keyPath: keyPath] },
            set: { newValue in model.update { $0[keyPath: keyPath] = newValue } })
    }
}
