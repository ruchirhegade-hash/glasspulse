import AppKit

@main
struct GlassPulseMain {
    static func main() {
        MainActor.assumeIsolated {
            let application = NSApplication.shared
            application.setActivationPolicy(.accessory)

            let delegate = AppDelegate()
            application.delegate = delegate
            application.run()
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

        controller.start()
    }

    func applicationWillTerminate(_ notification: Notification) {
        controller?.stop()
        menuBarController?.teardown()
        menuBarController = nil
        controller = nil
    }
}
