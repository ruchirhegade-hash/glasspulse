import AppKit
import Darwin

@main
struct GlassPulseMain {
    static func main() {
        MainActor.assumeIsolated {
            if hasAnotherRunningInstance() {
                exit(0)
            }

            let application = NSApplication.shared
            application.setActivationPolicy(.regular)

            let delegate = AppDelegate()
            application.delegate = delegate
            application.run()
        }
    }

    /// Prevents duplicate Menu Bar icons and desktop Cards if a second GlassPulse instance
    /// is launched, activating the already-running instance so the user sees its window.
    @MainActor
    private static func hasAnotherRunningInstance() -> Bool {
        let currentPID = ProcessInfo.processInfo.processIdentifier

        if let bundleID = Bundle.main.bundleIdentifier, !bundleID.isEmpty {
            let matchingBundle = NSRunningApplication.runningApplications(withBundleIdentifier: bundleID)
            if let existing = matchingBundle.first(where: { $0.processIdentifier != currentPID && !$0.isTerminated }) {
                existing.activate()
                return true
            }
        }

        let currentExecutableURL = (
            Bundle.main.executableURL
                ?? CommandLine.arguments.first.map { URL(fileURLWithPath: $0) }
        )?
            .standardizedFileURL
            .resolvingSymlinksInPath()

        guard let currentExecutableURL else {
            return false
        }

        if let existing = NSWorkspace.shared.runningApplications.first(where: { app in
            guard app.processIdentifier != currentPID, !app.isTerminated else {
                return false
            }
            guard let otherExecutableURL = app.executableURL?.standardizedFileURL.resolvingSymlinksInPath() else {
                return false
            }
            return otherExecutableURL == currentExecutableURL
        }) {
            existing.activate()
            return true
        }

        return false
    }
}

@MainActor
private final class AppDelegate: NSObject, NSApplicationDelegate {
    private var controller: GlassPulseController?
    private var menuBarController: MenuBarController?

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApplication.shared.setActivationPolicy(.regular)

        let controller = GlassPulseController()
        let menuBarController = MenuBarController(controller: controller)
        self.controller = controller
        self.menuBarController = menuBarController

        installMainMenu()
        controller.start()

        let launchInBackground = CommandLine.arguments.contains("--background")
        if !launchInBackground {
            controller.openMainWindow(tab: .monitor, closePopover: false)
        }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        controller?.openMainWindow(tab: .monitor, closePopover: true)
        return true
    }

    func applicationWillTerminate(_ notification: Notification) {
        controller?.stop()
        menuBarController?.teardown()
        menuBarController = nil
        controller = nil
    }

    /// Installs the standard macOS application menu bar so key equivalents (`⌘1`, `⌘2`, `⌘,`,
    /// `⌘⇧M`, `⌘⇧A`, `⌘W`, `⌘Q`, and text editing shortcuts in the process search field) work natively.
    private func installMainMenu() {
        let mainMenu = NSMenu(title: "MainMenu")

        // App Menu (GlassPulse)
        let appMenuItem = NSMenuItem()
        let appMenu = NSMenu(title: "GlassPulse")

        let openMonitorItem = NSMenuItem(
            title: "Open Monitor",
            action: #selector(openMonitor(_:)),
            keyEquivalent: "1"
        )
        openMonitorItem.keyEquivalentModifierMask = [.command]
        openMonitorItem.target = self
        appMenu.addItem(openMonitorItem)

        let settingsCommaItem = NSMenuItem(
            title: "Settings…",
            action: #selector(openSettings(_:)),
            keyEquivalent: ","
        )
        settingsCommaItem.keyEquivalentModifierMask = [.command]
        settingsCommaItem.target = self
        appMenu.addItem(settingsCommaItem)

        let settingsTabItem = NSMenuItem(
            title: "Show Settings Tab",
            action: #selector(openSettings(_:)),
            keyEquivalent: "2"
        )
        settingsTabItem.keyEquivalentModifierMask = [.command]
        settingsTabItem.target = self
        appMenu.addItem(settingsTabItem)

        appMenu.addItem(.separator())

        let sideModeItem = NSMenuItem(
            title: "Toggle Side Mode",
            action: #selector(toggleSideMode(_:)),
            keyEquivalent: "m"
        )
        sideModeItem.keyEquivalentModifierMask = [.command, .shift]
        sideModeItem.target = self
        appMenu.addItem(sideModeItem)

        let arrangeItem = NSMenuItem(
            title: "Toggle Arrange Mode",
            action: #selector(toggleArrangeMode(_:)),
            keyEquivalent: "a"
        )
        arrangeItem.keyEquivalentModifierMask = [.command, .shift]
        arrangeItem.target = self
        appMenu.addItem(arrangeItem)

        appMenu.addItem(.separator())

        let closeWindowItem = NSMenuItem(
            title: "Close Window",
            action: #selector(NSWindow.performClose(_:)),
            keyEquivalent: "w"
        )
        closeWindowItem.keyEquivalentModifierMask = [.command]
        appMenu.addItem(closeWindowItem)

        appMenu.addItem(.separator())

        let quitItem = NSMenuItem(
            title: "Quit GlassPulse",
            action: #selector(quitApplication(_:)),
            keyEquivalent: "q"
        )
        quitItem.keyEquivalentModifierMask = [.command]
        quitItem.target = self
        appMenu.addItem(quitItem)

        appMenuItem.submenu = appMenu
        mainMenu.addItem(appMenuItem)

        // Edit Menu (enables standard ⌘X / ⌘C / ⌘V / ⌘A in TextField controls)
        let editMenuItem = NSMenuItem()
        let editMenu = NSMenu(title: "Edit")
        editMenu.addItem(withTitle: "Cut", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        editMenu.addItem(withTitle: "Copy", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        editMenu.addItem(withTitle: "Paste", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        editMenu.addItem(withTitle: "Select All", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        editMenuItem.submenu = editMenu
        mainMenu.addItem(editMenuItem)

        NSApplication.shared.mainMenu = mainMenu
    }

    @objc
    private func openMonitor(_ sender: Any?) {
        controller?.openMainWindow(tab: .monitor, closePopover: true)
    }

    @objc
    private func openSettings(_ sender: Any?) {
        controller?.openMainWindow(tab: .settings, closePopover: true)
    }

    @objc
    private func toggleSideMode(_ sender: Any?) {
        controller?.toggleMonitorMode()
    }

    @objc
    private func toggleArrangeMode(_ sender: Any?) {
        controller?.toggleArrangeMode()
    }

    @objc
    private func quitApplication(_ sender: Any?) {
        NSApplication.shared.terminate(sender)
    }
}
