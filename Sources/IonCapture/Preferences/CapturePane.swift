import IonCaptureCore
import SwiftUI

struct CapturePane: View {
    let model: SettingsModel

    var body: some View {
        Form {
            Section {
                Picker("Self-timer", selection: model.binding(\.timerSeconds)) {
                    Text("Off").tag(0.0)
                    Text("3 seconds").tag(3.0)
                    Text("5 seconds").tag(5.0)
                    Text("10 seconds").tag(10.0)
                }
            }

            Section("Area") {
                Toggle(isOn: model.binding(\.freezeScreenDuringSelection)) {
                    Text("Freeze the screen while selecting")
                    Text("Also shows a magnifier for pixel-precise selection.")
                }
            }

            Section("Fullscreen") {
                Toggle("Capture every display", isOn: model.binding(\.captureAllDisplays))
                Toggle("Include the mouse pointer", isOn: model.binding(\.showCursorInFullscreen))
            }

            Section("Window") {
                Toggle("Add drop shadow", isOn: model.binding(\.windowCaptureShadow))
                Picker("Padding", selection: model.binding(\.windowCapturePadding)) {
                    Text("None").tag(0.0)
                    Text("15 px").tag(15.0)
                    Text("30 px").tag(30.0)
                    Text("60 px").tag(60.0)
                }
                Picker(selection: model.binding(\.windowCaptureBackground)) {
                    Text("Transparent").tag(PadBackground.clear)
                    Text("White").tag(PadBackground.white)
                    Text("Black").tag(PadBackground.black)
                } label: {
                    Text("Background")
                    Text("Transparent needs PNG. JPEG uses white instead.")
                }
            }

            Section("Every Capture") {
                Toggle("Downscale Retina captures to 1x", isOn: model.binding(\.downscaleRetina))
                Toggle(isOn: model.binding(\.padCaptures)) {
                    Text("Add space around captures")
                    Text("30 px of white on every side, with a drop shadow.")
                }
            }
        }
    }
}
