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

            let menu = try #require(self.clickSettings(gear, delegate: delegate), "Clicking the gear should open settings")
            #expect(self.commands(in: menu) == ["Hide Widget", "Lock Position", "Launch at Login", "Quit RAMDeck"])
            #expect(menu.item(withTitle: "Quit RAMDeck")?.keyEquivalent == "q")
            let lock = try #require(menu.item(withTitle: "Lock Position"))
            menu.performActionForItem(at: menu.index(of: lock))
            #expect(Preferences.isPositionLocked)

            let lockedMenu = try #require(self.clickSettings(gear, delegate: delegate))
            #expect(self.commands(in: lockedMenu) == ["Hide Widget", "Unlock Position", "Launch at Login", "Quit RAMDeck"])
            let unlock = try #require(lockedMenu.item(withTitle: "Unlock Position"))
            lockedMenu.performActionForItem(at: lockedMenu.index(of: unlock))
            #expect(!Preferences.isPositionLocked)

            let hide = try #require(lockedMenu.item(withTitle: "Hide Widget"))
            lockedMenu.performActionForItem(at: lockedMenu.index(of: hide))
            self.settleAppKitEvents()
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
        menuController(for: delegate).flatMap { Mirror(reflecting: $0).children.compactMap { $0.value as? NSStatusItem }.first }
    }

    @MainActor
    private func menuController(for delegate: AppDelegate) -> StatusMenuController? {
        Mirror(reflecting: delegate).children.compactMap { $0.value as? StatusMenuController }.first
    }

    @MainActor
    private func settingsButton(in view: NSView) -> NSButton? {
        if let button = view as? NSButton, button.accessibilityIdentifier() == "widget-settings" {
            return button
        }
        return view.subviews.lazy.compactMap { self.settingsButton(in: $0) }.first
    }

    /// Clicks the gear with the controller's menu presenter swapped for one that records the menu.
    /// The real presenter runs `NSMenu.popUp`, a modal menu-tracking loop that never ends on a headless runner.
    @MainActor
    private func clickSettings(_ gear: NSButton, delegate: AppDelegate) -> NSMenu? {
        guard let controller = menuController(for: delegate) else { return nil }
        let observation = MenuObservation()
        let realPresenter = controller.presentMenu
        controller.presentMenu = { menu, button in
            #expect(button === gear, "The menu should open from the gear that was clicked")
            // AppKit asks the delegate to refresh the menu as it opens; do the same.
            menu.delegate?.menuNeedsUpdate?(menu)
            observation.menu = menu
        }
        defer { controller.presentMenu = realPresenter }
        gear.performClick(nil)
        settleAppKitEvents()
        return observation.menu
    }

    /// Handles the window-server events that clicking and hiding produce, as `NSApplication.run` would.
    /// There is no AppKit event loop in a test process: when such an event arrives while the main thread
    /// idles in Swift's main executor, AppKit stops the main run loop to wake its (absent) event loop,
    /// and since Swift 6.2 that ends the whole test process with status 0 (swiftlang/swift#91716).
    /// Window-server events trail the change that caused them by 100-150 ms, so wait for a quiet spell.
    @MainActor
    private func settleAppKitEvents(quietFor quiet: TimeInterval = 0.3) {
        let deadline = Date().addingTimeInterval(3)
        while Date() < deadline,
              let event = NSApp.nextEvent(matching: .any, until: Date().addingTimeInterval(quiet),
                                          inMode: .default, dequeue: true) {
            // Deliver window and system bookkeeping; ignore stray input from whoever is at the Mac.
            if [.appKitDefined, .systemDefined, .applicationDefined].contains(event.type) {
                NSApp.sendEvent(event)
            }
        }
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
