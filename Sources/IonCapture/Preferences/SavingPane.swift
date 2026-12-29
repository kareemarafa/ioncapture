import AppKit
import IonCaptureCore
import SwiftUI

struct SavingPane: View {
    let model: SettingsModel

    var body: some View {
        Form {
            Section {
                Toggle(isOn: model.binding(\.autoSaveCaptures)) {
                    Text("Save every capture automatically")
                    Text(model.settings.autoSaveCaptures
                        ? "Captures go straight to the folder below."
                        : "Captures are temporary until you press Save on the "
                            + "thumbnail. Dragging one out doesn't save it.")
                }
                LabeledContent("Folder") {
                    HStack {
                        Text(displayPath)
                            .lineLimit(1)
                            .truncationMode(.middle)
                            .help(model.settings.resolvedSaveDirectory.path)
                        Button("Choose…") { chooseDirectory() }
                    }
                }
            }

            Section("File") {
                Picker("Format", selection: formatBinding) {
                    Text("PNG").tag(FormatChoice.png)
                    Text("JPEG").tag(FormatChoice.jpeg)
                }
                .pickerStyle(.segmented)
                if case .jpeg(let quality) = model.settings.format {
                    Slider(value: qualityBinding(quality), in: 0.3...1.0) {
                        Text("Quality: \(Int((quality * 100).rounded()))%")
                    }
                }
                TextField("Name", text: model.binding(\.filenameTemplate))
                LabeledContent("Example") {
                    Text(exampleName)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
                Text("%y year, %m month, %d day, %H hour, %M minute, %S second")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private var displayPath: String {
        (model.settings.resolvedSaveDirectory.path as NSString).abbreviatingWithTildeInPath
    }

    private var exampleName: String {
        FilenameTemplate.render(model.settings.filenameTemplate, date: Date())
            + "." + model.settings.format.fileExtension
    }

    private enum FormatChoice: Hashable {
        case png
        case jpeg
    }

    private var formatBinding: Binding<FormatChoice> {
        Binding(
            get: { if case .jpeg = model.settings.format { .jpeg } else { .png } },
            set: { choice in
                model.update {
                    $0.format = choice == .png ? .png : .jpeg(quality: 0.9)
                }
            })
    }

    private func qualityBinding(_ current: Double) -> Binding<Double> {
        Binding(
            get: { current },
            set: { newValue in model.update { $0.format = .jpeg(quality: newValue) } })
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
