#if os(macOS)
import AppKit
import RAMCore

/// Wires the data model, desktop panel and settings menu together.
@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var panelController: PanelController?
    private var menuController: StatusMenuController?

    func applicationDidFinishLaunching(_ notification: Notification) {
        // `RAMDeck --demo` shows fixed sample data. Handy for screenshots and UI work.
        let source: MemorySource = CommandLine.arguments.contains("--demo")
            ? FakeMemorySource.demo()
            : DarwinMemorySource()

        let model = WidgetModel(source: source)
        let panelController = PanelController(model: model)
        self.panelController = panelController
        self.menuController = StatusMenuController(panelController: panelController)

        if Preferences.isWidgetVisible {
            panelController.show()
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        panelController?.stop()
    }
}
#endif
