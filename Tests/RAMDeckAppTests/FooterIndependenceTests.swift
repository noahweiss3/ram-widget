#if os(macOS)
import AppKit
import RAMCore
import Testing
@testable import RAMDeckApp

@Suite @MainActor
struct FooterIndependenceTests {
    @Test func footerPreferenceAppliesWithMemoryBreakdownCollapsed() async throws {
        let application = NSApplication.shared
        let suiteName = "RAMDeck.FooterIndependenceTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let model = WidgetModel(source: FakeMemorySource.demo(), defaults: defaults)
        model.start()
        defer { model.stop() }
        for _ in 0..<150 where model.snapshot == nil {
            try await Task.sleep(nanoseconds: 20_000_000)
        }
        try #require(model.snapshot != nil, "The demo widget must have memory data")

        let standard = UserDefaults.standard
        let savedWidgetPreferences = ["widgetVisible", "widgetTopLeft"].map { ($0, standard.object(forKey: $0)) }
        defer {
            for (key, value) in savedWidgetPreferences {
                if let value { standard.set(value, forKey: key) } else { standard.removeObject(forKey: key) }
            }
        }
        let existingWindows = Set(application.windows.map(ObjectIdentifier.init))
        let controller = PanelController(model: model)
        let panel = controller.panel
        controller.show()
        defer {
            controller.hide()
            panel.close()
        }
        let content = try #require(panel.contentView)
        let breakdown = try #require(button(in: content, id: "memory-breakdown"))
        let gear = try #require(button(in: content, id: "widget-appearance"))
        gear.performClick(nil)
        let settingsWindow = application.windows.first {
            $0.isVisible && $0.title == "RAMDeck Settings" && !existingWindows.contains(ObjectIdentifier($0))
        }
        let window = try #require(settingsWindow)
        let settings = try #require(window.contentView)
        let footer = try #require(button(in: settings, id: "appearance-footer-stats"))
        #expect(footer.state == .on)

        let expandedWithFooter = panel.frame
        footer.performClick(nil)
        let expandedWithoutFooter = panel.frame
        let footerHeight = expandedWithFooter.height - expandedWithoutFooter.height
        try #require(footerHeight > 0, "The footer occupies space in the expanded widget")

        breakdown.performClick(nil)
        let collapsedWithoutFooter = panel.frame
        #expect((breakdown.accessibilityValue() as? NSNumber)?.boolValue == false)
        #expect(collapsedWithoutFooter.height < expandedWithoutFooter.height)

        footer.performClick(nil)
        let collapsedWithFooter = panel.frame
        #expect((breakdown.accessibilityValue() as? NSNumber)?.boolValue == false)
        #expect(collapsedWithFooter.height < expandedWithFooter.height)
        #expect(abs(collapsedWithFooter.height - collapsedWithoutFooter.height - footerHeight) <= 0.5,
                "The compact widget reserves the same space for the footer as the expanded widget")
        #expect(defaults.object(forKey: "widgetShowsFooterStats") as? Bool == true)

        footer.performClick(nil)
        let collapsedAfterDisabling = panel.frame
        #expect(abs(collapsedAfterDisabling.height - collapsedWithoutFooter.height) <= 0.5)
        #expect(defaults.object(forKey: "widgetShowsFooterStats") as? Bool == false)
        for frame in [expandedWithoutFooter, collapsedWithoutFooter, collapsedWithFooter, collapsedAfterDisabling] {
            #expect(abs(frame.minX - expandedWithFooter.minX) <= 0.5)
            #expect(abs(frame.maxY - expandedWithFooter.maxY) <= 0.5)
        }
    }

    private func button(in view: NSView, id: String) -> NSButton? {
        if let button = view as? NSButton, button.accessibilityIdentifier() == id { return button }
        for child in view.subviews {
            if let button = button(in: child, id: id) { return button }
        }
        return nil
    }
}
#endif
