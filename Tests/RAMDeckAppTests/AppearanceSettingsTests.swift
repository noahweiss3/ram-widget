#if os(macOS)
import AppKit
import RAMCore
import Testing
@testable import RAMDeckApp

@Suite(.serialized)
@MainActor
struct AppearanceSettingsTests {
    @Test func nativeGearAppliesAndPersistsAppearance() async throws {
        let application = NSApplication.shared
        let defaults = UserDefaults.standard
        let domain = Bundle.main.bundleIdentifier ?? ProcessInfo.processInfo.processName
        let previous = defaults.persistentDomain(forName: domain) ?? [:]
        let appearanceKeys = ["widgetChartStyle", "widgetAppCount", "widgetShowsFooterStats"]
        for key in appearanceKeys { defaults.removeObject(forKey: key) }
        defer {
            for key in appearanceKeys + ["widgetVisible", "widgetTopLeft"] {
                defaults.set(previous[key], forKey: key)
            }
        }

        let existingWindows = Set(application.windows.map(ObjectIdentifier.init))
        func settingsWindows() -> [NSWindow] {
            application.windows.filter {
                $0.title == "RAMDeck Settings" && !existingWindows.contains(ObjectIdentifier($0))
            }
        }
        let model = WidgetModel(source: FakeMemorySource.demo())
        let controller = PanelController(model: model)
        controller.show()
        defer {
            settingsWindows().forEach { $0.close() }
            controller.hide()
            controller.panel.close()
            settleAppKitEvents()
        }
        try #require(await waitUntil { model.snapshot != nil }, "The demo widget must have memory data")
        let panel = controller.panel
        let content = try #require(panel.contentView)
        content.layoutSubtreeIfNeeded()
        let gear: NSButton = try #require(control(in: content, id: "widget-appearance"),
                                         "The widget must have a direct Appearance settings gear")
        #expect(!gear.isHiddenOrHasHiddenAncestor && gear.isEnabled)
        #expect(gear.acceptsFirstMouse(for: nil))
        let gearCenter = NSPoint(x: gear.bounds.midX, y: gear.bounds.midY)
        #expect(content.hitTest(gear.convert(gearCenter, to: content.superview)) === gear,
                "An ordinary pointer click must reach the Appearance settings gear")

        let visibleWindow = openSettings(with: gear, from: settingsWindows)
        let window = try #require(visibleWindow,
                                  "The gear must open a native settings window directly")
        let settings = try #require(window.contentView)
        let chart: NSSegmentedControl = try #require(control(in: settings, id: "appearance-chart-style"))
        let count: NSPopUpButton = try #require(control(in: settings, id: "appearance-app-count"))
        let footer: NSButton = try #require(control(in: settings, id: "appearance-footer-stats"))
        #expect((0..<chart.segmentCount).map { chart.label(forSegment: $0) } == ["Ring", "Stacked Bar", "Compact Ranked Bars"])
        #expect(count.itemTitles == (1...10).map { String($0) })
        #expect(chart.selectedSegment == 0)
        #expect(count.titleOfSelectedItem == "8")
        #expect(footer.state == .on)

        let initialFrame = panel.frame
        count.selectItem(withTitle: "3")
        try sendSelectedValue(count)
        try #require(await waitUntil { panel.frame.height < initialFrame.height },
                     "Showing fewer apps should immediately shorten the widget")
        expectSameTopLeft(panel.frame, initialFrame)

        let ringFrame = panel.frame
        chart.selectedSegment = 1
        try sendSelectedValue(chart)
        try #require(await waitUntil { panel.frame.height < ringFrame.height },
                     "Switching from the ring to Stacked Bar should shorten the widget")
        expectSameTopLeft(panel.frame, initialFrame)

        chart.selectedSegment = 0
        try sendSelectedValue(chart)
        try #require(await waitUntil { abs(panel.frame.height - ringFrame.height) <= 0.5 },
                     "Switching to Ring should restore its previous layout")
        expectSameTopLeft(panel.frame, initialFrame)

        chart.selectedSegment = 2
        try sendSelectedValue(chart)
        try #require(await waitUntil { panel.frame.height < ringFrame.height },
                     "Switching from the ring to Compact Ranked Bars should shorten the widget")
        expectSameTopLeft(panel.frame, initialFrame)

        let frameWithFooter = panel.frame
        footer.performClick(nil)
        settleAppKitEvents()
        try #require(await waitUntil { panel.frame.height < frameWithFooter.height },
                     "Disabling the footer should remove its space from the widget")
        let savedFrame = panel.frame
        expectSameTopLeft(savedFrame, initialFrame)

        window.close()
        settleAppKitEvents()
        #expect(settingsWindows().allSatisfy { !$0.isVisible })
        let reopenedWindow = openSettings(with: gear, from: settingsWindows)
        try expectSavedControls(in: #require(reopenedWindow))

        settingsWindows().forEach { $0.close() }
        controller.hide()
        settleAppKitEvents()
        let relaunchedModel = WidgetModel(source: FakeMemorySource.demo())
        let relaunched = PanelController(model: relaunchedModel)
        relaunched.show()
        defer {
            relaunched.hide()
            relaunched.panel.close()
            settleAppKitEvents()
        }
        try #require(await waitUntil { relaunchedModel.snapshot != nil })
        #expect(await waitUntil { abs(relaunched.panel.frame.height - savedFrame.height) <= 0.5 },
                "A fresh widget should use the saved appearance")
        let relaunchedContent = try #require(relaunched.panel.contentView)
        let relaunchedGear: NSButton = try #require(control(in: relaunchedContent, id: "widget-appearance"))
        let relaunchedWindow = openSettings(with: relaunchedGear, from: settingsWindows)
        try expectSavedControls(in: #require(relaunchedWindow))
    }

    /// Clicks a gear and returns the settings window it shows.
    private func openSettings(with gear: NSButton, from settingsWindows: () -> [NSWindow]) -> NSWindow? {
        gear.performClick(nil)
        settleAppKitEvents()
        return settingsWindows().first(where: \.isVisible)
    }

    /// Handles the window-server events that showing, keying and closing windows produce, as
    /// `NSApplication.run` would. There is no AppKit event loop in a test process: when such an event
    /// arrives while the main thread idles in Swift's main executor, AppKit stops the main run loop
    /// to wake its (absent) event loop, and since Swift 6.2 that ends the whole test process with
    /// status 0 (swiftlang/swift#91716). Waiting for events here keeps those wake-ups inside AppKit.
    /// Window-server events trail the change that caused them by 100-150 ms, so wait for a quiet spell.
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

    private func expectSavedControls(in window: NSWindow) throws {
        let settings = try #require(window.contentView)
        let chart: NSSegmentedControl = try #require(control(in: settings, id: "appearance-chart-style"))
        let count: NSPopUpButton = try #require(control(in: settings, id: "appearance-app-count"))
        let footer: NSButton = try #require(control(in: settings, id: "appearance-footer-stats"))
        #expect(chart.selectedSegment == 2)
        #expect(count.titleOfSelectedItem == "3")
        #expect(footer.state == .off)
    }

    private func expectSameTopLeft(_ frame: NSRect, _ original: NSRect) {
        #expect(abs(frame.minX - original.minX) <= 0.5)
        #expect(abs(frame.maxY - original.maxY) <= 0.5)
    }

    private func sendSelectedValue(_ control: NSControl) throws {
        let action = try #require(control.action)
        try #require(control.sendAction(action, to: control.target), "The native control must dispatch its action")
    }

    private func control<T: NSControl>(in view: NSView, id: String) -> T? {
        if let control = view as? T, control.accessibilityIdentifier() == id { return control }
        for child in view.subviews {
            if let control: T = control(in: child, id: id) { return control }
        }
        return nil
    }

    private func waitUntil(_ condition: () -> Bool) async -> Bool {
        let deadline = Date().addingTimeInterval(3)
        repeat {
            if condition() { return true }
            settleAppKitEvents(quietFor: 0.02)
            if condition() { return true }
            await Task.yield()
        } while Date() < deadline
        return condition()
    }
}
#endif
