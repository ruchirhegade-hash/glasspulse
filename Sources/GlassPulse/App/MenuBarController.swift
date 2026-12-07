import AppKit
import GlassPulseCore
import SwiftUI

/// Owns the macOS Menu Bar control hosting `MenuBarPopoverView`.
@MainActor
final class MenuBarController: NSObject, NSPopoverDelegate {
    private let controller: GlassPulseController
    private let statusItem: NSStatusItem
    private let popover: NSPopover
    private let onQuit: () -> Void

    init(
        controller: GlassPulseController,
        onQuit: @escaping @MainActor () -> Void = { NSApplication.shared.terminate(nil) }
    ) {
        self.controller = controller
        self.onQuit = onQuit
        self.statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        self.popover = NSPopover()
        super.init()

        configurePopover()
        configureStatusButton()
        updateStatusButton()

        controller.onStatusChanged = { [weak self] in
            self?.updateStatusButton()
        }
        controller.onRequestClosePopover = { [weak self] in
            self?.popover.performClose(nil)
        }
    }

    func updateStatusButton() {
        guard let button = statusItem.button else { return }

        let symbolName = controller.isArrangeMode
            ? "arrow.up.and.down.and.arrow.left.and.right"
            : "waveform.path.ecg"
        let config = NSImage.SymbolConfiguration(pointSize: 12, weight: .semibold)
        if let symbolImage = NSImage(systemSymbolName: symbolName, accessibilityDescription: "GlassPulse")?
            .withSymbolConfiguration(config)
        {
            symbolImage.isTemplate = true
            button.image = symbolImage
        }

        let summaryText = " " + controller.menuBarSummaryText
        let attributes: [NSAttributedString.Key: Any] = [
            .font: NSFont.monospacedDigitSystemFont(ofSize: 11.5, weight: .medium),
            .baselineOffset: 0.2,
        ]
        button.attributedTitle = NSAttributedString(string: summaryText, attributes: attributes)
        button.toolTip = controller.menuBarTooltip
    }

    func teardown() {
        controller.onStatusChanged = nil
        controller.onRequestClosePopover = nil
        popover.performClose(nil)
        NSStatusBar.system.removeStatusItem(statusItem)
    }

    // MARK: - Private Setup

    private func configurePopover() {
        popover.behavior = .transient
        popover.animates = true
        popover.delegate = self

        let rootView = MenuBarPopoverView(
            controller: controller,
            onOpenMonitor: { [weak self] in
                self?.popover.performClose(nil)
                self?.controller.openMainWindow(tab: .monitor, closePopover: false)
            },
            onOpenSettings: { [weak self] in
                self?.popover.performClose(nil)
                self?.controller.openMainWindow(tab: .settings, closePopover: false)
            },
            onQuit: { [weak self] in
                self?.popover.performClose(nil)
                self?.onQuit()
            }
        )
        let hostingController = NSHostingController(rootView: rootView)
        hostingController.sizingOptions = .preferredContentSize
        popover.contentViewController = hostingController
    }

    private func configureStatusButton() {
        guard let button = statusItem.button else { return }
        button.imagePosition = .imageLeading
        button.target = self
        button.action = #selector(togglePopover(_:))
        button.sendAction(on: [.leftMouseUp, .rightMouseUp])
        button.setAccessibilityLabel("GlassPulse Activity Monitor")
    }

    @objc
    private func togglePopover(_ sender: AnyObject?) {
        guard let button = statusItem.button else { return }
        if popover.isShown {
            popover.performClose(sender)
        } else {
            NSApp.activate(ignoringOtherApps: true)
            popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
            popover.contentViewController?.view.window?.makeKey()
        }
    }
}
