import AppKit
import GlassPulseCore
import SwiftUI

/// Owns and manages the single reusable native macOS Settings Window for GlassPulse.
/// Lazily creates a titled, closable, resizable frosted-vibrancy window and brings it
/// reliably to the foreground even when GlassPulse runs as an `.accessory` Menu Bar app.
@MainActor
final class SettingsWindowController: NSObject, NSWindowDelegate {
    private static let defaultSize = NSSize(width: 580, height: 660)
    private static let minimumSize = NSSize(width: 500, height: 520)

    /// Invoked when the user closes the Settings Window.
    var onClose: (() -> Void)?

    private let viewModel: SettingsViewModel
    private var window: NSWindow?
    private var hasCenteredWindow = false

    /// Whether the Settings Window is currently visible on screen.
    var isVisible: Bool {
        window?.isVisible ?? false
    }

    init(
        initialSnapshot: SettingsSnapshot,
        actions: SettingsActions
    ) {
        self.viewModel = SettingsViewModel(snapshot: initialSnapshot, actions: actions)
        super.init()
    }

    /// Shows the Settings Window, centering it on first open and bringing it to the foreground.
    func open() {
        let targetWindow = ensureWindow()

        if !hasCenteredWindow {
            targetWindow.center()
            hasCenteredWindow = true
        }

        if targetWindow.isMiniaturized {
            targetWindow.deminiaturize(nil)
        }

        NSApp.activate(ignoringOtherApps: true)
        targetWindow.makeKeyAndOrderFront(nil)
    }

    /// Updates the live Settings Window state in place without recreating the SwiftUI hierarchy.
    func update(snapshot: SettingsSnapshot) {
        guard viewModel.snapshot != snapshot else { return }
        viewModel.snapshot = snapshot
    }

    /// Closes the Settings Window cleanly while retaining it for fast subsequent opens.
    func close() {
        guard let window else { return }
        window.close()
    }

    // MARK: - NSWindowDelegate

    func windowWillClose(_ notification: Notification) {
        onClose?()
    }

    // MARK: - Window Construction

    private func ensureWindow() -> NSWindow {
        if let existing = window {
            return existing
        }

        let created = NSWindow(
            contentRect: NSRect(origin: .zero, size: Self.defaultSize),
            styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )

        created.title = "GlassPulse Settings"
        created.titleVisibility = .visible
        created.titlebarAppearsTransparent = true
        created.minSize = Self.minimumSize
        created.isReleasedWhenClosed = false
        created.isOpaque = false
        created.backgroundColor = .clear
        created.hasShadow = true
        created.isMovableByWindowBackground = false
        created.tabbingMode = .disallowed
        created.collectionBehavior = [.moveToActiveSpace]
        created.delegate = self

        let backdrop = NSVisualEffectView(frame: NSRect(origin: .zero, size: Self.defaultSize))
        backdrop.material = .underWindowBackground
        backdrop.blendingMode = .behindWindow
        backdrop.state = .followsWindowActiveState
        backdrop.autoresizingMask = [.width, .height]

        let hostingView = NSHostingView(rootView: SettingsView(viewModel: viewModel))
        hostingView.translatesAutoresizingMaskIntoConstraints = false
        hostingView.wantsLayer = true
        hostingView.layer?.backgroundColor = NSColor.clear.cgColor

        backdrop.addSubview(hostingView)
        NSLayoutConstraint.activate([
            hostingView.leadingAnchor.constraint(equalTo: backdrop.leadingAnchor),
            hostingView.trailingAnchor.constraint(equalTo: backdrop.trailingAnchor),
            hostingView.topAnchor.constraint(equalTo: backdrop.topAnchor),
            hostingView.bottomAnchor.constraint(equalTo: backdrop.bottomAnchor),
        ])

        created.contentView = backdrop
        self.window = created
        return created
    }
}
