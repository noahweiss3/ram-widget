#if os(macOS)
import AppKit
import RAMCore

/// Wires the three pieces together: the data model, the desktop panel and the menu bar item.
@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var model: WidgetModel?
    private var panelController: PanelController?
    private var menuController: StatusMenuController?

    func applicationDidFinishLaunching(_ notification: Notification) {
        // `RAMDeck --demo` shows fixed sample data. Handy for screenshots and UI work.
        let source: MemorySource = CommandLine.arguments.contains("--demo")
            ? FakeMemorySource.demo()
            : DarwinMemorySource()

        let model = WidgetModel(source: source)
        let panelController = PanelController(model: model)
        self.model = model
        self.panelController = panelController
        self.menuController = StatusMenuController(panelController: panelController)

        if Preferences.isWidgetVisible {
            panelController.show()
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        model?.stop()
    }
}
#endif
