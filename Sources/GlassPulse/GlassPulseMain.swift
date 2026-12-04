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
            application.setActivationPolicy(.accessory)

            let delegate = AppDelegate()
            application.delegate = delegate
            application.run()
        }
    }

    /// Prevents duplicate Menu Bar icons and desktop Cards if a second GlassPulse instance
    /// is launched (for example, when bootstrapping the LaunchAgent Supervisor while already running).
    @MainActor
    private static func hasAnotherRunningInstance() -> Bool {
        let currentPID = ProcessInfo.processInfo.processIdentifier

        if let bundleID = Bundle.main.bundleIdentifier, !bundleID.isEmpty {
            let matchingBundle = NSRunningApplication.runningApplications(withBundleIdentifier: bundleID)
            if matchingBundle.contains(where: { $0.processIdentifier != currentPID && !$0.isTerminated }) {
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

        return NSWorkspace.shared.runningApplications.contains { app in
            guard app.processIdentifier != currentPID, !app.isTerminated else {
                return false
            }
            guard let otherExecutableURL = app.executableURL?.standardizedFileURL.resolvingSymlinksInPath() else {
                return false
            }
            return otherExecutableURL == currentExecutableURL
        }
    }
}

@MainActor
private final class AppDelegate: NSObject, NSApplicationDelegate {
    private var controller: GlassPulseController?
    private var menuBarController: MenuBarController?

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApplication.shared.setActivationPolicy(.accessory)

        let controller = GlassPulseController()
        let menuBarController = MenuBarController(controller: controller)
        self.controller = controller
        self.menuBarController = menuBarController

        installMainMenu()
        controller.start()
    }

    func applicationWillTerminate(_ notification: Notification) {
        controller?.stop()
        menuBarController?.teardown()
        menuBarController = nil
        controller = nil
    }

    /// Installs a minimal standard application menu so key equivalents such as `⌘,`, `⌘⇧A`,
    /// `⌘W`, and `⌘Q` work reliably whenever the Menu Bar popover or Settings Window is active.
    private func installMainMenu() {
        let mainMenu = NSMenu(title: "MainMenu")
        let appMenuItem = NSMenuItem()
        let appMenu = NSMenu(title: "GlassPulse")

        let settingsItem = NSMenuItem(
            title: "Settings…",
            action: #selector(openSettings(_:)),
            keyEquivalent: ","
        )
        settingsItem.keyEquivalentModifierMask = [.command]
        settingsItem.target = self
        appMenu.addItem(settingsItem)

        appMenu.addItem(.separator())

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
        NSApplication.shared.mainMenu = mainMenu
    }

    @objc
    private func openSettings(_ sender: Any?) {
        controller?.openSettingsWindow()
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
