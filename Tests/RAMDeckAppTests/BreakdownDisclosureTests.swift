#if os(macOS)
import AppKit
import Testing
import RAMCore
@testable import RAMDeckApp

@Suite @MainActor
struct BreakdownDisclosureTests {
    @Test func disclosureCollapsesAndRestoresVisibleBreakdownWithoutMovingPanel() async throws {
        _ = NSApplication.shared
        let defaults = UserDefaults.standard
        let savedVisible = defaults.object(forKey: "widgetVisible")
        let savedPosition = defaults.object(forKey: "widgetTopLeft")
        defer {
            for (key, value) in [("widgetVisible", savedVisible), ("widgetTopLeft", savedPosition)] {
                if let value { defaults.set(value, forKey: key) } else { defaults.removeObject(forKey: key) }
            }
        }
        let model = WidgetModel(source: FakeMemorySource.demo())
        let controller = PanelController(model: model)
        controller.show()
        defer { controller.hide() }
        #expect(await waitUntil { model.snapshot != nil }, "Demo snapshot should load")
        let panel = controller.panel
        panel.contentView?.layoutSubtreeIfNeeded()

        let initialFrame = panel.frame
        let content = try #require(panel.contentView)
        let button = try #require(findButton(in: content, id: "memory-breakdown"),
                                   "The widget must provide a visible Memory Breakdown disclosure")
        #expect(!button.isHiddenOrHasHiddenAncestor)
        #expect(button.isEnabled)
        #expect((button.accessibilityValue() as? NSNumber)?.boolValue == true, "The disclosure reports expanded initially")
        #expect(button.title.localizedCaseInsensitiveContains("Memory Breakdown"))
        // A user click must reach the control without Option, despite the panel's drag overlay.
        let point = button.convert(NSPoint(x: button.bounds.midX, y: button.bounds.midY), to: panel.contentView)
        #expect(panel.contentView?.hitTest(point)?.isDescendant(of: button) == true,
                      "The disclosure must receive ordinary pointer clicks")
        button.performClick(nil)
        #expect(await waitUntil { panel.frame.height < initialFrame.height - 100 }, "The panel should become compact")
        let compactFrame = panel.frame
        #expect(abs(compactFrame.minX - initialFrame.minX) <= 0.5)
        #expect(abs(compactFrame.maxY - initialFrame.maxY) <= 0.5)
        #expect((button.accessibilityValue() as? NSNumber)?.boolValue == false, "The disclosure reports collapsed")
        #expect(!button.isHiddenOrHasHiddenAncestor, "The disclosure stays visible")

        button.performClick(nil)
        #expect(await waitUntil { abs(panel.frame.height - initialFrame.height) < 0.5 }, "The panel should regain its full height")
        #expect(abs(panel.frame.minX - initialFrame.minX) <= 0.5)
        #expect(abs(panel.frame.maxY - initialFrame.maxY) <= 0.5)
        #expect((button.accessibilityValue() as? NSNumber)?.boolValue == true, "The disclosure reports expanded again")
        #expect(!button.isHiddenOrHasHiddenAncestor)
    }

    private func findButton(in view: NSView, id: String) -> NSButton? {
        if let button = view as? NSButton, button.accessibilityIdentifier() == id { return button }
        for child in view.subviews {
            if let button = findButton(in: child, id: id) { return button }
        }
        return nil
    }

    private func waitUntil(_ condition: () -> Bool) async -> Bool {
        let deadline = Date().addingTimeInterval(3)
        repeat {
            if condition() { return true }
            try? await Task.sleep(nanoseconds: 20_000_000)
        } while Date() < deadline
        return condition()
    }
}
#endif
