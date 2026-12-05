#if os(macOS)
import AppKit

/// A borderless, transparent panel that lives just above the desktop icons.
///
/// It never becomes key or main, never activates the app, appears on every Space,
/// stays put in Mission Control, and lets clicks pass through unless the user is dragging it.
final class DesktopPanel: NSPanel {
    // Never take keyboard focus away from the app the user is working in.
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }

    /// Uses NSPanel's own designated initializer (no custom init, so nothing extra to override).
    static func make(size: NSSize) -> DesktopPanel {
        let panel = DesktopPanel(
            contentRect: NSRect(origin: .zero, size: size),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.isOpaque = false
        panel.backgroundColor = .clear
        // The card draws its own soft shadow; a window shadow would outline the transparent margin.
        panel.hasShadow = false
        // One step above the desktop icons: under every normal window, over the wallpaper.
        panel.level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.desktopIconWindow)) + 1)
        panel.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle]
        panel.ignoresMouseEvents = true
        panel.hidesOnDeactivate = false      // NSPanel defaults to true
        panel.isReleasedWhenClosed = false
        panel.isMovable = true
        panel.animationBehavior = .none
        return panel
    }
}

/// Transparent view laid over the SwiftUI content. When the panel accepts mouse events
/// (Option held), a click anywhere on the card starts a native window drag.
final class DragHandleView: NSView {
    override func mouseDown(with event: NSEvent) {
        window?.performDrag(with: event)
    }

    // The panel is never key, so the very first click must already count.
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}
#endif
