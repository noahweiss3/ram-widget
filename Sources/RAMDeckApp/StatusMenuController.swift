#if os(macOS)
import AppKit
import ServiceManagement

/// Owns the desktop settings menu and the recovery button that appears while the widget is hidden.
@MainActor
final class StatusMenuController: NSObject, NSMenuDelegate {
    private let statusItem: NSStatusItem
    private let panelController: PanelController
    private let menu = NSMenu()

    private let lockItem: NSMenuItem
    private let hintItem: NSMenuItem
    private let loginItem: NSMenuItem

    /// Shows the settings menu under the gear. AppKit calls `menuNeedsUpdate(_:)` as the menu opens.
    /// Tests replace this so they never enter AppKit's modal menu-tracking loop.
    var presentMenu: (NSMenu, NSButton) -> Void = { menu, button in
        let anchor = NSPoint(x: button.bounds.minX, y: button.bounds.minY)
        menu.popUp(positioning: nil, at: anchor, in: button)
    }

    init(panelController: PanelController) {
        self.panelController = panelController
        lockItem = NSMenuItem(title: "Lock Position", action: nil, keyEquivalent: "")
        hintItem = NSMenuItem(title: "Hold ⌥ Option and drag to move", action: nil, keyEquivalent: "")
        loginItem = NSMenuItem(title: "Launch at Login", action: nil, keyEquivalent: "")
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        super.init()

        if let button = statusItem.button {
            let image = NSImage(systemSymbolName: "memorychip", accessibilityDescription: "Show Widget")
            image?.isTemplate = true
            button.image = image
            button.toolTip = "Show Widget"
            button.setAccessibilityLabel("Show Widget")
            button.target = self
            button.action = #selector(showWidget)
        }
        statusItem.isVisible = !Preferences.isWidgetVisible
        panelController.onVisibilityChanged = { [weak self] isVisible in
            self?.statusItem.isVisible = !isVisible
        }
        panelController.settingsButton.target = self
        panelController.settingsButton.action = #selector(showSettings(_:))

        let hideItem = NSMenuItem(title: "Hide Widget", action: #selector(hideWidget), keyEquivalent: "")
        lockItem.action = #selector(toggleLock)
        loginItem.action = #selector(toggleLaunchAtLogin)
        for item in [hideItem, lockItem, loginItem] { item.target = self }
        hintItem.isEnabled = false   // greyed-out help text

        menu.autoenablesItems = false
        menu.delegate = self
        menu.addItem(hideItem)
        menu.addItem(.separator())
        menu.addItem(lockItem)
        menu.addItem(hintItem)
        menu.addItem(.separator())
        menu.addItem(loginItem)
        menu.addItem(.separator())
        let quitItem = NSMenuItem(title: "Quit RAMDeck", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        quitItem.target = NSApp
        menu.addItem(quitItem)
    }

    /// Refresh titles and check marks each time the menu opens.
    func menuNeedsUpdate(_ menu: NSMenu) {
        let locked = panelController.isPositionLocked
        lockItem.title = locked ? "Unlock Position" : "Lock Position"
        hintItem.isHidden = locked

        // SMAppService only works for a real .app bundle (not `swift run`).
        loginItem.isEnabled = LaunchAtLogin.isAvailable
        loginItem.state = LaunchAtLogin.isEnabled ? .on : .off
    }

    @objc private func showSettings(_ sender: NSButton) {
        presentMenu(menu, sender)
    }

    @objc private func hideWidget() {
        panelController.hide()
    }

    @objc private func showWidget() {
        panelController.show()
    }

    @objc private func toggleLock() {
        panelController.isPositionLocked.toggle()
    }

    @objc private func toggleLaunchAtLogin() {
        do {
            try LaunchAtLogin.setEnabled(!LaunchAtLogin.isEnabled)
        } catch {
            let alert = NSAlert()
            alert.messageText = "Couldn’t change Launch at Login"
            alert.informativeText = error.localizedDescription
            NSApp.activate(ignoringOtherApps: true)
            alert.runModal()
        }
    }
}

/// Thin wrapper over `SMAppService.mainApp` (macOS 13+).
enum LaunchAtLogin {
    static var isAvailable: Bool {
        Bundle.main.bundleURL.pathExtension == "app"
    }

    static var isEnabled: Bool {
        SMAppService.mainApp.status == .enabled
    }

    static func setEnabled(_ enabled: Bool) throws {
        if enabled {
            try SMAppService.mainApp.register()
            // The user may have to allow it once in System Settings › General › Login Items.
            if SMAppService.mainApp.status == .requiresApproval {
                SMAppService.openSystemSettingsLoginItems()
            }
        } else {
            try SMAppService.mainApp.unregister()
        }
    }
}
#endif
