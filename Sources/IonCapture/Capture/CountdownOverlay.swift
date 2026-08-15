import AppKit
import SwiftUI

/// Big on-screen countdown shown before a timed capture.
@MainActor
final class CountdownOverlay {

    private var panel: NSPanel?

    func show(_ remaining: Int, on screen: NSScreen) {
        if panel == nil {
            let panel = NSPanel(
                contentRect: NSRect(x: 0, y: 0, width: 160, height: 160),
                styleMask: [.borderless, .nonactivatingPanel],
                backing: .buffered,
                defer: false)
            panel.isOpaque = false
            panel.backgroundColor = .clear
            panel.hasShadow = false
            panel.level = .screenSaver
            panel.ignoresMouseEvents = true
            panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
            self.panel = panel
        }
        guard let panel else { return }
        panel.contentView = NSHostingView(rootView: CountdownBadge(number: remaining))
        let frame = screen.frame
        panel.setFrame(
            NSRect(
                x: frame.midX - 80, y: frame.midY - 80, width: 160, height: 160),
            display: true)
        panel.orderFrontRegardless()
    }

    func hide() {
        panel?.orderOut(nil)
        panel = nil
    }
}

private struct CountdownBadge: View {
    let number: Int

    var body: some View {
        Text("\(number)")
            .font(.system(size: 72, weight: .bold, design: .rounded))
            .foregroundStyle(.white)
            .frame(width: 140, height: 140)
            .background(.black.opacity(0.55), in: Circle())
            .overlay(Circle().strokeBorder(.white.opacity(0.4), lineWidth: 2))
    }
}
