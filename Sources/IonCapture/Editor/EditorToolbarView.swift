import IonCaptureCore
import SwiftUI

struct EditorToolbarView: View {
    @Bindable var viewModel: EditorViewModel
    let onSave: () -> Void
    let onSaveAs: () -> Void

    private static let tools: [(EditorTool, String, String)] = [
        (.select, "cursorarrow", "Select"),
        (.draw(.arrow), "arrow.up.right", "Arrow"),
        (.draw(.line), "line.diagonal", "Line"),
        (.draw(.rectangle), "rectangle", "Rectangle"),
        (.draw(.filledRectangle), "rectangle.fill", "Filled Rectangle"),
        (.draw(.ellipse), "circle", "Ellipse"),
        (.draw(.pen), "scribble", "Pen"),
        (.draw(.highlighter), "highlighter", "Highlighter"),
        (.draw(.text), "textformat", "Text"),
        (.draw(.counter), "1.circle", "Counter"),
        (.draw(.blur), "squareshape.split.3x3", "Pixelate"),
        (.draw(.gaussianBlur), "drop.fill", "Blur"),
        (.draw(.spotlight), "flashlight.on.fill", "Spotlight"),
        (.crop, "crop", "Crop"),
    ]

    var body: some View {
        HStack(spacing: 8) {
            toolButtons
            Divider().frame(height: 20)
            colorSwatches
            Divider().frame(height: 20)
            widthPicker
            Divider().frame(height: 20)
            historyButtons
            optionsMenu
            backgroundMenu
            Spacer()
            actionButtons
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(.bar)
    }

    // MARK: - Options (arrow style, text style, crop aspect)

    private var optionsMenu: some View {
        Menu {
            Picker("Arrow Style", selection: $viewModel.arrowCurved) {
                Text("Straight").tag(false)
                Text("Curved").tag(true)
            }
            Picker("Text Style", selection: $viewModel.textStyle) {
                Text("Plain").tag(TextAnnotationStyle.plain)
                Text("Boxed").tag(TextAnnotationStyle.boxed)
                Text("Outlined").tag(TextAnnotationStyle.outlined)
            }
            Picker("Crop Aspect", selection: cropAspectBinding) {
                Text("Free").tag(CGFloat?.none)
                Text("1:1").tag(CGFloat?.some(1))
                Text("4:3").tag(CGFloat?.some(4.0 / 3.0))
                Text("16:9").tag(CGFloat?.some(16.0 / 9.0))
            }
        } label: {
            Image(systemName: "slider.horizontal.3")
        }
        .menuStyle(.borderlessButton)
        .frame(width: 34)
        .help("Tool options")
    }

    private var cropAspectBinding: Binding<CGFloat?> {
        Binding(
            get: { viewModel.cropAspect },
            set: { viewModel.cropAspect = $0 })
    }

    // MARK: - Background frame

    private var backgroundMenu: some View {
        Menu {
            Picker("Background", selection: fillBinding) {
                Text("None").tag(FillChoice.none)
                Text("White").tag(FillChoice.white)
                Text("Black").tag(FillChoice.black)
                Text("Indigo Gradient").tag(FillChoice.indigo)
                Text("Sunset Gradient").tag(FillChoice.sunset)
            }
            if viewModel.background.isEnabled {
                Picker("Padding", selection: paddingBinding) {
                    Text("15").tag(CGFloat(15))
                    Text("30").tag(CGFloat(30))
                    Text("60").tag(CGFloat(60))
                    Text("90").tag(CGFloat(90))
                }
                Toggle("Shadow", isOn: shadowBinding)
                Picker("Aspect", selection: backgroundAspectBinding) {
                    Text("Free").tag(CGFloat?.none)
                    Text("1:1").tag(CGFloat?.some(1))
                    Text("4:3").tag(CGFloat?.some(4.0 / 3.0))
                    Text("16:9").tag(CGFloat?.some(16.0 / 9.0))
                }
            }
        } label: {
            Image(systemName: "photo.on.rectangle.angled")
        }
        .menuStyle(.borderlessButton)
        .frame(width: 34)
        .help("Background frame")
    }

    private enum FillChoice: Hashable {
        case none
        case white
        case black
        case indigo
        case sunset

        var fill: EditorBackground.Fill? {
            switch self {
            case .none: nil
            case .white: .color(.white)
            case .black: .color(.black)
            case .indigo:
                .gradient(
                    top: AnnotationColor(red: 0.35, green: 0.30, blue: 0.90),
                    bottom: AnnotationColor(red: 0.15, green: 0.55, blue: 0.95))
            case .sunset:
                .gradient(
                    top: AnnotationColor(red: 0.98, green: 0.45, blue: 0.35),
                    bottom: AnnotationColor(red: 0.95, green: 0.70, blue: 0.25))
            }
        }
    }

    private var fillBinding: Binding<FillChoice> {
        Binding(
            get: {
                switch viewModel.background.fill {
                case nil: .none
                case .color(.white): .white
                case .color: .black
                case .gradient(let top, _):
                    top.red < 0.5 ? .indigo : .sunset
                }
            },
            set: { viewModel.setBackgroundFill($0.fill) })
    }

    private var paddingBinding: Binding<CGFloat> {
        Binding(
            get: { viewModel.background.padding },
            set: { viewModel.setBackgroundPadding($0) })
    }

    private var shadowBinding: Binding<Bool> {
        Binding(
            get: { viewModel.background.shadow },
            set: { _ in viewModel.toggleBackgroundShadow() })
    }

    private var backgroundAspectBinding: Binding<CGFloat?> {
        Binding(
            get: { viewModel.background.aspect },
            set: { viewModel.setBackgroundAspect($0) })
    }

    private var toolButtons: some View {
        HStack(spacing: 2) {
            ForEach(Self.tools, id: \.1) { tool, symbol, help in
                Button {
                    viewModel.tool = tool
                } label: {
                    Image(systemName: symbol)
                        .frame(width: 26, height: 22)
                }
                .buttonStyle(.borderless)
                .background(
                    viewModel.tool == tool
                        ? AnyShapeStyle(.selection) : AnyShapeStyle(.clear),
                    in: RoundedRectangle(cornerRadius: 5))
                .help(help)
            }
        }
    }

    private var colorSwatches: some View {
        HStack(spacing: 5) {
            ForEach(Array(AnnotationColor.palette.enumerated()), id: \.offset) {
                _, swatch in
                Button {
                    viewModel.color = swatch
                } label: {
                    Circle()
                        .fill(Color(
                            red: swatch.red, green: swatch.green, blue: swatch.blue))
                        .frame(width: 14, height: 14)
                        .overlay(
                            Circle().strokeBorder(
                                viewModel.color == swatch
                                    ? Color.accentColor : Color.primary.opacity(0.25),
                                lineWidth: viewModel.color == swatch ? 2 : 0.5))
                }
                .buttonStyle(.plain)
            }
        }
    }

    private var widthPicker: some View {
        HStack(spacing: 4) {
            ForEach([2, 4, 8], id: \.self) { width in
                Button {
                    viewModel.lineWidth = CGFloat(width)
                } label: {
                    Circle()
                        .fill(.primary)
                        .frame(width: CGFloat(width + 4), height: CGFloat(width + 4))
                        .frame(width: 20, height: 20)
                }
                .buttonStyle(.borderless)
                .background(
                    viewModel.lineWidth == CGFloat(width)
                        ? AnyShapeStyle(.selection) : AnyShapeStyle(.clear),
                    in: RoundedRectangle(cornerRadius: 5))
                .help("\(width) pt")
            }
        }
    }

    private var historyButtons: some View {
        HStack(spacing: 2) {
            Button {
                viewModel.undo()
            } label: {
                Image(systemName: "arrow.uturn.backward")
            }
            .disabled(!viewModel.canUndo)
            .help("Undo (⌘Z)")
            Button {
                viewModel.redo()
            } label: {
                Image(systemName: "arrow.uturn.forward")
            }
            .disabled(!viewModel.canRedo)
            .help("Redo (⇧⌘Z)")
        }
        .buttonStyle(.borderless)
    }

    private var actionButtons: some View {
        HStack(spacing: 8) {
            Button("Copy") { viewModel.copyToClipboard() }
                .help("Copy flattened image (⌘C)")
            Menu("Save") {
                Button("Save (⌘S)") { onSave() }
                Button("Save As…") { onSaveAs() }
            }
            .frame(width: 70)
        }
    }
}
