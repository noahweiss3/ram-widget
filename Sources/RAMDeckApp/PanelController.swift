#if os(macOS)
import AppKit
import SwiftUI

/// Owns the desktop panel: content, position, visibility, and the Option-to-drag behaviour.
@MainActor
final class PanelController: NSObject {
    let panel: DesktopPanel
    let settingsButton = WidgetControlButton(frame: .zero)
    private let appearanceButton = WidgetControlButton(frame: .zero)
    private let breakdownButton = WidgetControlButton(frame: .zero)
    private let dragHandle = DragHandleView(frame: .zero)
    private let model: WidgetModel
    private var appearanceSettings: AppearanceSettingsController?
    private var globalMouseMonitor: Any?
    private var localMouseMonitor: Any?

    private(set) var isVisible = false
    var onVisibilityChanged: ((Bool) -> Void)?

    var isPositionLocked: Bool {
        get { Preferences.isPositionLocked }
        set {
            Preferences.isPositionLocked = newValue
            updateInteractivity(modifiers: NSEvent.modifierFlags)
        }
    }

    init(model: WidgetModel) {
        self.model = model
        let size = Layout.windowSize(appearance: model.appearance, isBreakdownExpanded: model.isBreakdownExpanded)
        panel = DesktopPanel.make(size: size)
        super.init()

        let container = NSView(frame: NSRect(origin: .zero, size: size))
        let hosting = NSHostingView(rootView: WidgetView(model: model))
        hosting.frame = container.bounds
        hosting.autoresizingMask = [.width, .height]
        dragHandle.frame = container.bounds
        dragHandle.autoresizingMask = [.width, .height]
        dragHandle.isHidden = true
        container.addSubview(hosting)
        configureHeaderButton(settingsButton, in: container, column: 1,
                              symbol: "ellipsis", label: "Widget Actions", identifier: "widget-settings")
        configureHeaderButton(appearanceButton, in: container, column: 0,
                              symbol: "gearshape", label: "Appearance Settings", identifier: "widget-appearance")
        appearanceButton.target = self
        appearanceButton.action = #selector(showAppearanceSettings)
        configureBreakdownButton(in: container)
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
    }

    // MARK: Visibility

    func show() {
        guard !isVisible else { return }
        isVisible = true
        Preferences.isWidgetVisible = true
        panel.orderFrontRegardless()     // shows the panel without activating RAMDeck
        installMouseMonitors()
        updateInteractivity(modifiers: NSEvent.modifierFlags)
        model.start()
        onVisibilityChanged?(true)
    }

    func hide() {
        isVisible = false
        Preferences.isWidgetVisible = false
        panel.orderOut(nil)
        stop()
        onVisibilityChanged?(false)
    }

    func stop() {
        appearanceSettings?.close()
        if let globalMouseMonitor { NSEvent.removeMonitor(globalMouseMonitor) }
        if let localMouseMonitor { NSEvent.removeMonitor(localMouseMonitor) }
        globalMouseMonitor = nil
        localMouseMonitor = nil
        panel.ignoresMouseEvents = true
        dragHandle.isHidden = true
        model.isMovable = false
        model.stop()
    }

    // MARK: Mouse interaction

    private func configureHeaderButton(_ button: WidgetControlButton, in container: NSView, column: CGFloat,
                                       symbol: String, label: String, identifier: String) {
        let size: CGFloat = 24
        let rightInset = Layout.shadowMargin + 10
        let topInset = Layout.shadowMargin + Layout.cardPadding
        button.frame = NSRect(x: container.bounds.maxX - rightInset - size - column * (size + 2),
                              y: container.bounds.maxY - topInset - size,
                              width: size, height: size)
        button.autoresizingMask = [.minXMargin, .minYMargin]
        button.isBordered = false
        button.imagePosition = .imageOnly
        button.image = NSImage(systemSymbolName: symbol, accessibilityDescription: label)?
            .withSymbolConfiguration(.init(pointSize: 13, weight: .medium))
        button.contentTintColor = .secondaryLabelColor
        button.toolTip = label
        button.setAccessibilityLabel(label)
        button.setAccessibilityIdentifier(identifier)
        container.addSubview(button)
    }

    @objc private func showAppearanceSettings() {
        if appearanceSettings == nil {
            appearanceSettings = AppearanceSettingsController { [weak self] appearance in
                guard let self else { return }
                model.updateAppearance(appearance)
                resizeToFitWidget()
            }
        }
        appearanceSettings?.show(appearance: model.appearance, alongside: panel)
    }

    private func configureBreakdownButton(in container: NSView) {
        breakdownButton.frame = NSRect(x: Layout.shadowMargin + Layout.cardPadding,
                                       y: 0,
                                       width: Layout.cardWidth - Layout.cardPadding * 2,
                                       height: Layout.disclosureHeight)
        breakdownButton.autoresizingMask = [.width, .minYMargin]
        breakdownButton.title = "Memory Breakdown"
        breakdownButton.font = .systemFont(ofSize: 12, weight: .semibold)
        breakdownButton.alignment = .left
        breakdownButton.isBordered = false
        breakdownButton.imagePosition = .imageLeading
        breakdownButton.contentTintColor = .secondaryLabelColor
        breakdownButton.setAccessibilityLabel(breakdownButton.title)
        breakdownButton.setAccessibilityIdentifier("memory-breakdown")
        breakdownButton.setAccessibilityRole(.disclosureTriangle)
        breakdownButton.target = self
        breakdownButton.action = #selector(toggleMemoryBreakdown)
        container.addSubview(breakdownButton)
        updateBreakdownButton()
    }

    private func updateBreakdownButton() {
        if let container = breakdownButton.superview {
            var frame = breakdownButton.frame
            frame.origin.y = container.bounds.maxY - Layout.disclosureTop(appearance: model.appearance)
                - Layout.disclosureHeight
            breakdownButton.frame = frame
        }
        let expanded = model.isBreakdownExpanded
        breakdownButton.image = NSImage(systemSymbolName: expanded ? "chevron.down" : "chevron.right",
                                        accessibilityDescription: nil)?
            .withSymbolConfiguration(.init(pointSize: 10, weight: .semibold))
        breakdownButton.setAccessibilityValue(NSNumber(value: expanded))
        breakdownButton.setAccessibilityExpanded(expanded)
    }

    @objc private func toggleMemoryBreakdown() {
        model.isBreakdownExpanded.toggle()
        resizeToFitWidget()
    }

    private func resizeToFitWidget() {
        let frame = panel.frame
        let size = Layout.windowSize(appearance: model.appearance, isBreakdownExpanded: model.isBreakdownExpanded)
        if frame.size != size {
            let origin = NSPoint(x: frame.minX, y: frame.maxY - size.height)
            panel.setFrame(NSRect(origin: origin, size: size), display: true)
        }
        updateBreakdownButton()
        updateInteractivity(modifiers: NSEvent.modifierFlags)
    }

    private func installMouseMonitors() {
        let events: NSEvent.EventTypeMask = [.flagsChanged, .mouseMoved]
        globalMouseMonitor = NSEvent.addGlobalMonitorForEvents(matching: events) { [weak self] event in
            let flags = event.modifierFlags
            MainActor.assumeIsolated { self?.updateInteractivity(modifiers: flags) }
        }
        localMouseMonitor = NSEvent.addLocalMonitorForEvents(matching: events) { [weak self] event in
            let flags = event.modifierFlags
            MainActor.assumeIsolated { self?.updateInteractivity(modifiers: flags) }
            return event
        }
    }

    private func updateInteractivity(modifiers: NSEvent.ModifierFlags) {
        let movable = isVisible && !isPositionLocked && modifiers.contains(.option)
        let ignoresMouseEvents = !(movable || (isVisible && pointerIsOverControl))
        if panel.ignoresMouseEvents != ignoresMouseEvents { panel.ignoresMouseEvents = ignoresMouseEvents }
        if dragHandle.isHidden == movable { dragHandle.isHidden = !movable }
        if model.isMovable != movable { model.isMovable = movable }
    }

    private var pointerIsOverControl: Bool {
        let pointer = NSEvent.mouseLocation
        guard panel.frame.contains(pointer) else { return false }
        let windowPoint = panel.convertPoint(fromScreen: pointer)
        return panel.contentView?.subviews.contains { view in
            guard let button = view as? WidgetControlButton, button.isEnabled, !button.isHidden else { return false }
            return button.bounds.contains(button.convert(windowPoint, from: nil))
        } ?? false
    }

    // MARK: Position

    @objc private func panelDidMove(_ notification: Notification) {
        Preferences.widgetTopLeft = NSPoint(x: panel.frame.minX, y: panel.frame.maxY)
        updateInteractivity(modifiers: NSEvent.modifierFlags)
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
        let topLeft = NSPoint(x: visible.maxX - Layout.windowWidth - 8, y: visible.maxY - 8)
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
