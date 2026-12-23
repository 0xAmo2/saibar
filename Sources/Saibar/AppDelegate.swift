import AppKit
import SwiftUI

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private let settings = AppSettings()
    private var controller: IslandController?
    private var pet: PetController?
    private var statusItem: NSStatusItem?
    private var settingsWindow: NSWindow?
    private let navigation = SettingsNavigation()

    func applicationDidFinishLaunching(_ notification: Notification) {
        AgentConnector.updateHelper()
        AgentConnector.updateHooks()
        let controller = IslandController(settings: settings) { [weak self] in self?.showSettings() }
        self.controller = controller
        let pet = PetController(model: controller.model) { controller.notchPoint }
        settings.onChange { pet.update() }
        self.pet = pet

        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        let icon = NSImage(named: "MenuBarIcon")
        icon?.isTemplate = true // drawn in the menu bar's own color
        icon?.accessibilityDescription = "Saibar"
        item.button?.image = icon
        let menu = NSMenu()
        menu.addItem(withTitle: "Settings…", action: #selector(showSettings), keyEquivalent: ",").target = self
        menu.addItem(withTitle: "Dana’s Shop…", action: #selector(showShop), keyEquivalent: "").target = self
        menu.addItem(withTitle: "Check for Updates…", action: #selector(checkForUpdates), keyEquivalent: "").target = self
        menu.addItem(.separator())
        menu.addItem(withTitle: "Quit Saibar", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        item.menu = menu
        statusItem = item

        // The island is invisible when idle, so show something on first launch.
        if !UserDefaults.standard.bool(forKey: "hasLaunched") {
            UserDefaults.standard.set(true, forKey: "hasLaunched")
            showSettings()
        }
    }

    /// Opening the app again while it runs brings up Settings.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        showSettings()
        return false
    }

    @objc private func showShop() {
        navigation.page = .shop
        showSettings()
    }

    @objc private func checkForUpdates() {
        navigation.page = .updates
        showSettings()
        guard let updater = controller?.model.updater, updater.isConfigured else { return }
        Task { await updater.check() }
    }

    @objc private func showSettings() {
        if settingsWindow == nil, let model = controller?.model {
            let host = NSHostingController(rootView: SettingsView(settings: settings, model: model, navigation: navigation))
            let window = NSWindow(contentViewController: host)
            window.title = "Saibar"
            window.styleMask = [.titled, .closable, .miniaturizable, .fullSizeContentView]
            window.titlebarAppearsTransparent = true
            window.titleVisibility = .hidden
            window.appearance = NSAppearance(named: .darkAqua)
            window.backgroundColor = NSColor(red: 0.035, green: 0.082, blue: 0.102, alpha: 1)
            window.isReleasedWhenClosed = false
            window.center()
            settingsWindow = window
        }
        NSApp.activate(ignoringOtherApps: true)
        settingsWindow?.makeKeyAndOrderFront(nil)
    }
}
