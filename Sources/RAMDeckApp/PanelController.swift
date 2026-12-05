#if os(macOS)
import AppKit
import SwiftUI

/// Owns the desktop panel: content, position, visibility, and the Option-to-drag behaviour.
@MainActor
final class PanelController: NSObject {
    let panel: DesktopPanel
    private let model: WidgetModel
    private var globalFlagsMonitor: Any?
    private var localFlagsMonitor: Any?

    private(set) var isVisible = false

    var isPositionLocked: Bool {
        get { Preferences.isPositionLocked }
        set {
            Preferences.isPositionLocked = newValue
            updateInteractivity(modifiers: NSEvent.modifierFlags)
        }
    }

    init(model: WidgetModel) {
        self.model = model
        panel = DesktopPanel.make(size: Layout.windowSize)
        super.init()

        // SwiftUI content with a transparent drag handle on top of it.
        let container = NSView(frame: NSRect(origin: .zero, size: Layout.windowSize))
        let hosting = NSHostingView(rootView: WidgetView(model: model))
        hosting.frame = container.bounds
        hosting.autoresizingMask = [.width, .height]
        let dragHandle = DragHandleView(frame: container.bounds)
        dragHandle.autoresizingMask = [.width, .height]
        container.addSubview(hosting)
        container.addSubview(dragHandle)
        panel.contentView = container

        restorePosition()

        let center = NotificationCenter.default
        center.addObserver(self, selector: #selector(panelDidMove(_:)),
                           name: NSWindow.didMoveNotification, object: panel)
        center.addObserver(self, selector: #selector(screensChanged(_:)),
                           name: NSApplication.didChangeScreenParametersNotification, object: nil)

        // No sampling while the displays sleep.
        let workspace = NSWorkspace.shared.notificationCenter
        workspace.addObserver(self, selector: #selector(screensDidSleep(_:)),
                              name: NSWorkspace.screensDidSleepNotification, object: nil)
        workspace.addObserver(self, selector: #selector(screensDidWake(_:)),
                              name: NSWorkspace.screensDidWakeNotification, object: nil)

        installModifierMonitors()
    }

    // MARK: Visibility

    func show() {
        isVisible = true
        Preferences.isWidgetVisible = true
        panel.orderFrontRegardless()     // shows the panel without activating RAMDeck
        model.start()
    }

    func hide() {
        isVisible = false
        Preferences.isWidgetVisible = false
        panel.orderOut(nil)
        model.stop()                     // a hidden widget costs nothing
    }

    // MARK: Option-to-drag

    /// Option is a modifier, so `.flagsChanged` is the only event we listen for: it fires
    /// when a modifier key goes up or down and never for ordinary typing.
    private func installModifierMonitors() {
        globalFlagsMonitor = NSEvent.addGlobalMonitorForEvents(matching: .flagsChanged) { [weak self] event in
            let flags = event.modifierFlags
            MainActor.assumeIsolated { self?.updateInteractivity(modifiers: flags) }
        }
        localFlagsMonitor = NSEvent.addLocalMonitorForEvents(matching: .flagsChanged) { [weak self] event in
            let flags = event.modifierFlags
            MainActor.assumeIsolated { self?.updateInteractivity(modifiers: flags) }
            return event
        }
    }

    private func updateInteractivity(modifiers: NSEvent.ModifierFlags) {
        let movable = isVisible && !isPositionLocked && modifiers.contains(.option)
        panel.ignoresMouseEvents = !movable
        if model.isMovable != movable { model.isMovable = movable }
    }

    // MARK: Position

    @objc private func panelDidMove(_ notification: Notification) {
        Preferences.widgetTopLeft = NSPoint(x: panel.frame.minX, y: panel.frame.maxY)
    }

    @objc private func screensChanged(_ notification: Notification) {
        if !isOnSomeScreen(panel.frame) { moveToDefaultPosition() }
    }

    @objc private func screensDidSleep(_ notification: Notification) {
        model.stop()
    }

    @objc private func screensDidWake(_ notification: Notification) {
        if isVisible { model.start() }
    }

    private func restorePosition() {
        if let topLeft = Preferences.widgetTopLeft {
            panel.setFrameTopLeftPoint(topLeft)
            if isOnSomeScreen(panel.frame) { return }
        }
        moveToDefaultPosition()
    }

    /// Top-right corner of the main screen, clear of the menu bar.
    private func moveToDefaultPosition() {
        guard let screen = NSScreen.main ?? NSScreen.screens.first else { return }
        let visible = screen.visibleFrame
        let topLeft = NSPoint(x: visible.maxX - Layout.windowSize.width - 8, y: visible.maxY - 8)
        panel.setFrameTopLeftPoint(topLeft)
    }

    /// True if enough of the card is on a connected display to grab it again.
    private func isOnSomeScreen(_ frame: NSRect) -> Bool {
        NSScreen.screens.contains { screen in
            let overlap = screen.visibleFrame.intersection(frame)
            return overlap.width >= 80 && overlap.height >= 80
        }
    }
}
#endif
