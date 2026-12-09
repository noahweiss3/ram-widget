#if os(macOS)
import AppKit
import Testing
@testable import RAMDeckApp

@Suite(.serialized)
struct WidgetSettingsTests {
    @Test
    @MainActor
    func testVisibleWidgetDoesNotShowMenuBarChip() throws {
        try withLaunchedApp(savedVisibility: nil) { delegate, panel in
            #expect(panel.isVisible)
            #expect(self.statusItem(for: delegate)?.isVisible != true,
                    "A visible desktop widget should not have a menu bar chip")
        }
    }

    @Test
    @MainActor
    func testSavedHiddenWidgetCanBeRestoredWithOneClickOnTheChip() throws {
        try withLaunchedApp(savedVisibility: false) { delegate, panel in
            #expect(!panel.isVisible)

            let item = try #require(self.statusItem(for: delegate))
            #expect(item.isVisible)
            try #require(item.menu == nil, "The recovery chip should restore the widget directly")
            let button = try #require(item.button)
            #expect(button.accessibilityLabel() == "Show Widget")
            try #require(button.action != nil, "Clicking the recovery chip should show the widget")
            button.performClick(nil)

            #expect(panel.isVisible)
            #expect(Preferences.isWidgetVisible)
            #expect(self.statusItem(for: delegate)?.isVisible != true)
        }
    }

    @Test
    @MainActor
    func testGearOpensTheSettingsMenuAndCanHideTheWidget() throws {
        try withLaunchedApp(savedVisibility: true) { delegate, panel in
            let content = try #require(panel.contentView)
            content.layoutSubtreeIfNeeded()
            let gear = try #require(self.settingsButton(in: content),
                                    "The desktop widget needs a clickable settings gear")
            #expect(gear.acceptsFirstMouse(for: nil), "The gear must work when the widget is inactive")
            let center = NSPoint(x: gear.bounds.midX, y: gear.bounds.midY)
            #expect(content.hitTest(gear.convert(center, to: content.superview)) === gear,
                    "The drag handle must let a normal click reach the gear")

            let menu = try #require(self.clickSettings(gear), "Clicking the gear should open settings")
            #expect(self.commands(in: menu) == ["Hide Widget", "Lock Position", "Launch at Login", "Quit RAMDeck"])
            #expect(menu.item(withTitle: "Quit RAMDeck")?.keyEquivalent == "q")
            let lock = try #require(menu.item(withTitle: "Lock Position"))
            menu.performActionForItem(at: menu.index(of: lock))
            #expect(Preferences.isPositionLocked)

            let lockedMenu = try #require(self.clickSettings(gear))
            #expect(self.commands(in: lockedMenu) == ["Hide Widget", "Unlock Position", "Launch at Login", "Quit RAMDeck"])
            let unlock = try #require(lockedMenu.item(withTitle: "Unlock Position"))
            lockedMenu.performActionForItem(at: lockedMenu.index(of: unlock))
            #expect(!Preferences.isPositionLocked)

            let hide = try #require(lockedMenu.item(withTitle: "Hide Widget"))
            lockedMenu.performActionForItem(at: lockedMenu.index(of: hide))
            #expect(!panel.isVisible)
            #expect(!Preferences.isWidgetVisible)
            #expect(self.statusItem(for: delegate)?.isVisible == true)
        }
    }

    @MainActor
    private func withLaunchedApp(
        savedVisibility: Bool?,
        run: (AppDelegate, DesktopPanel) throws -> Void
    ) throws {
        let application = NSApplication.shared
        let defaults = UserDefaults.standard
        let domain = Bundle.main.bundleIdentifier ?? ProcessInfo.processInfo.processName
        let previous = defaults.persistentDomain(forName: domain) ?? [:]
        let keys = ["widgetVisible", "positionLocked", "widgetTopLeft"]
        defer {
            for key in keys {
                defaults.set(previous[key], forKey: key)
            }
        }

        defaults.set(savedVisibility, forKey: "widgetVisible")
        defaults.set(false, forKey: "positionLocked")
        let existingWindows = Set(application.windows.map(ObjectIdentifier.init))
        let delegate = AppDelegate()
        delegate.applicationDidFinishLaunching(Notification(name: NSApplication.didFinishLaunchingNotification))
        let panel = application.windows.first { $0 is DesktopPanel && !existingWindows.contains(ObjectIdentifier($0)) }
        defer {
            delegate.applicationWillTerminate(Notification(name: NSApplication.willTerminateNotification))
            panel?.close()
            if let item = statusItem(for: delegate) {
                NSStatusBar.system.removeStatusItem(item)
            }
        }
        try run(delegate, #require(panel as? DesktopPanel))
    }

    @MainActor
    private func statusItem(for delegate: AppDelegate) -> NSStatusItem? {
        // AppKit has no public enumeration of an application's status items.
        let controller = Mirror(reflecting: delegate).children.compactMap { $0.value as? StatusMenuController }.first
        return controller.flatMap { Mirror(reflecting: $0).children.compactMap { $0.value as? NSStatusItem }.first }
    }

    @MainActor
    private func settingsButton(in view: NSView) -> NSButton? {
        if let button = view as? NSButton, button.accessibilityIdentifier() == "widget-settings" {
            return button
        }
        return view.subviews.lazy.compactMap { self.settingsButton(in: $0) }.first
    }

    @MainActor
    private func clickSettings(_ gear: NSButton) -> NSMenu? {
        let observation = MenuObservation()
        let center = NotificationCenter.default
        let observer = center.addObserver(forName: NSMenu.didBeginTrackingNotification, object: nil, queue: nil) {
            notification in
            MainActor.assumeIsolated {
                guard let menu = notification.object as? NSMenu else { return }
                observation.menu = menu
                // Dismiss the real popup as soon as AppKit enters its menu tracking loop.
                CFRunLoopPerformBlock(CFRunLoopGetMain(), RunLoop.Mode.eventTracking.rawValue as CFString) {
                    menu.cancelTrackingWithoutAnimation()
                }
            }
        }
        defer { center.removeObserver(observer) }
        gear.performClick(nil)
        return observation.menu
    }

    @MainActor
    private func commands(in menu: NSMenu) -> [String] {
        menu.items.filter { !$0.isHidden && $0.action != nil }.map(\.title)
    }

    @MainActor
    private final class MenuObservation {
        var menu: NSMenu?
    }
}
#endif
