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
        (.draw(.ellipse), "circle", "Ellipse"),
        (.draw(.pen), "scribble", "Pen"),
        (.draw(.highlighter), "highlighter", "Highlighter"),
        (.draw(.text), "textformat", "Text"),
        (.draw(.counter), "1.circle", "Counter"),
        (.draw(.blur), "squareshape.split.3x3", "Pixelate"),
        (.crop, "crop", "Crop"),
    ]

    var body: some View {
        HStack(spacing: 10) {
            toolButtons
            Divider().frame(height: 20)
            colorSwatches
            Divider().frame(height: 20)
            widthPicker
            Divider().frame(height: 20)
            historyButtons
            Spacer()
            actionButtons
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(.bar)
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
