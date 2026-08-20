import AppKit
import SwiftUI

/// The vertical stack of capture thumbnails inside the Quick Access panel.
/// Newest card sits at the bottom corner; older captures push upward.
struct QuickAccessStackView: View {
    let controller: QuickAccessPanelController

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            ForEach(controller.entries.reversed()) { entry in
                ThumbnailCardView(controller: controller, entry: entry)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
        .padding(.leading, 16)
        .padding(.bottom, 16)
        .animation(.easeInOut(duration: 0.15), value: controller.entries)
    }
}

/// One capture card: drag-out, click to annotate, hover actions,
/// right-click context menu.
struct ThumbnailCardView: View {
    let controller: QuickAccessPanelController
    let entry: ThumbnailEntry

    @State private var isHovered = false
    @State private var thumbnail: NSImage?

    private var cardSize: CGSize { QuickAccessPanelController.cardSize }

    var body: some View {
        ZStack {
            if let image = thumbnail {
                Image(nsImage: image)
                    .resizable()
                    .aspectRatio(contentMode: .fit)
                    .frame(maxWidth: cardSize.width, maxHeight: cardSize.height)
            }
            FileDragView(
                fileURL: entry.url,
                preview: thumbnail,
                onDragStarted: { controller.dragDidStart(entry) },
                onDragEnded: { dropped in
                    controller.dragDidEnd(entry, dropped: dropped)
                },
                onClick: { controller.editEntry(entry) },
                onRightClick: { view, event in
                    controller.showContextMenu(for: view, with: event, entry: entry)
                })
            if isHovered {
                actionOverlay
                    .transition(.opacity.animation(.easeInOut(duration: 0.15)))
            }
        }
        .frame(width: cardSize.width, height: cardSize.height)
        .background(.black.opacity(0.2))
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder(.white.opacity(0.25), lineWidth: 0.5))
        .shadow(color: .black.opacity(0.35), radius: 14, y: 6)
        .onHover { hovering in
            withAnimation(.easeInOut(duration: 0.15)) { isHovered = hovering }
            if hovering {
                controller.pauseAutoDismiss(for: entry)
            } else {
                controller.resumeAutoDismiss(for: entry)
            }
        }
        .onAppear { thumbnail = NSImage(contentsOf: entry.url) }
    }

    private var actionOverlay: some View {
        ZStack {
            // Scrim must not intercept events: drags start on the AppKit
            // drag view beneath it; only the buttons stay clickable.
            Color.black.opacity(0.45)
                .allowsHitTesting(false)
            VStack {
                HStack {
                    iconButton("pencil.circle.fill") { controller.editEntry(entry) }
                    Spacer()
                    iconButton("xmark.circle.fill") { controller.dismiss(entry.id) }
                }
                Spacer()
                HStack(spacing: 8) {
                    pillButton("Copy") { controller.copyToClipboard(entry) }
                    // Unsaved captures live in a temp folder; Save is the
                    // one-press way to keep them (Save As… in the menu).
                    pillButton(entry.savedToDisk ? "Reveal" : "Save") {
                        controller.saveOrReveal(entry)
                    }
                }
            }
            .padding(8)
        }
    }

    private func iconButton(
        _ systemName: String, action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Image(systemName: systemName)
                .symbolRenderingMode(.palette)
                .foregroundStyle(.white, .white.opacity(0.25))
                .font(.system(size: 17))
        }
        .buttonStyle(.plain)
    }

    private func pillButton(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(.black.opacity(0.85))
                .padding(.horizontal, 10)
                .padding(.vertical, 4)
                .background(.white.opacity(0.9), in: Capsule())
        }
        .buttonStyle(.plain)
    }
}
