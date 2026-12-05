#if os(macOS)
import AppKit
import ServiceManagement

/// The menu bar item: Show/Hide, Lock/Unlock, Launch at Login, Quit.
@MainActor
final class StatusMenuController: NSObject, NSMenuDelegate {
    private let statusItem: NSStatusItem
    private let panelController: PanelController

    private let visibilityItem: NSMenuItem
    private let lockItem: NSMenuItem
    private let hintItem: NSMenuItem
    private let loginItem: NSMenuItem

    init(panelController: PanelController) {
        self.panelController = panelController
        visibilityItem = NSMenuItem(title: "Hide Widget", action: nil, keyEquivalent: "")
        lockItem = NSMenuItem(title: "Lock Position", action: nil, keyEquivalent: "")
        hintItem = NSMenuItem(title: "Hold ⌥ Option and drag to move", action: nil, keyEquivalent: "")
        loginItem = NSMenuItem(title: "Launch at Login", action: nil, keyEquivalent: "")
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        super.init()

        if let button = statusItem.button {
            let image = NSImage(systemSymbolName: "memorychip", accessibilityDescription: "RAMDeck")
            image?.isTemplate = true
            button.image = image
            button.toolTip = "RAMDeck"
        }

        visibilityItem.action = #selector(toggleVisibility)
        lockItem.action = #selector(toggleLock)
        loginItem.action = #selector(toggleLaunchAtLogin)
        for item in [visibilityItem, lockItem, loginItem] { item.target = self }
        hintItem.isEnabled = false   // greyed-out help text

        let menu = NSMenu()
        menu.autoenablesItems = false
        menu.delegate = self
        menu.addItem(visibilityItem)
        menu.addItem(.separator())
        menu.addItem(lockItem)
        menu.addItem(hintItem)
        menu.addItem(.separator())
        menu.addItem(loginItem)
        menu.addItem(.separator())
        menu.addItem(NSMenuItem(title: "Quit RAMDeck", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"))
        statusItem.menu = menu
    }

    /// Refresh titles and check marks each time the menu opens.
    func menuNeedsUpdate(_ menu: NSMenu) {
        visibilityItem.title = panelController.isVisible ? "Hide Widget" : "Show Widget"

        let locked = panelController.isPositionLocked
        lockItem.title = locked ? "Unlock Position" : "Lock Position"
        hintItem.isHidden = locked || !panelController.isVisible

        // SMAppService only works for a real .app bundle (not `swift run`).
        loginItem.isEnabled = LaunchAtLogin.isAvailable
        loginItem.state = LaunchAtLogin.isEnabled ? .on : .off
    }

    @objc private func toggleVisibility() {
        if panelController.isVisible {
            panelController.hide()
        } else {
            panelController.show()
        }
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
