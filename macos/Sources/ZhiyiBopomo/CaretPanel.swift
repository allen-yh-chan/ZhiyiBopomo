import AppKit

/// A click-through insertion line. The client remains the only view drawing text.
@MainActor
final class CaretPanel {
    private let window = PanelWindow(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel],
                                     backing: .buffered, defer: true)

    init() {
        window.ignoresMouseEvents = true
        window.hasShadow = false
        window.backgroundColor = .systemTeal
        window.level = .popUpMenu
        window.hidesOnDeactivate = false
        window.isReleasedWhenClosed = false
    }

    func hide() { window.orderOut(nil) }

    func show(_ frame: NSRect) {
        guard NSScreen.screens.contains(where: { $0.visibleFrame.contains(frame) }) else { hide(); return }
        window.setFrame(frame, display: true)
        window.orderFrontRegardless()
    }
}
