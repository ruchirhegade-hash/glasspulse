import AppKit
import GlassPulseCore
import SwiftUI

/// Owns and manages the single reusable native macOS application window for GlassPulse,
/// hosting both the live Monitor Dashboard and the embedded Settings tab over a frosted
/// monochrome vibrancy backdrop.
@MainActor
final class MainWindowController: NSObject, NSWindowDelegate {
    private static let defaultSize = NSSize(width: 560, height: 840)
    private static let minimumSize = NSSize(width: 420, height: 540)

    /// Invoked whenever the window becomes visible or hidden/minimized.
    var onVisibilityChanged: ((Bool) -> Void)?

    private let viewModel: MainWindowViewModel
    private var window: NSWindow?
    private var hasCenteredWindow = false

    /// Whether the main application window is currently open and unminimized on screen.
    var isVisible: Bool {
        guard let window else { return false }
        return window.isVisible && !window.isMiniaturized
    }

    init(
        initialSnapshot: SettingsSnapshot,
        actions: SettingsActions,
        initialHistory: [MetricKind: [Double]] = [:],
        initialLoadAverage: LoadAverage = .zero,
        initialProcesses: [ProcessSummary] = [],
        onToggleAllDesktopCards: @escaping @MainActor () -> Void
    ) {
        let settingsViewModel = SettingsViewModel(snapshot: initialSnapshot, actions: actions)
        self.viewModel = MainWindowViewModel(
            selectedTab: .monitor,
            settingsViewModel: settingsViewModel,
            historyByMetric: initialHistory,
            loadAverage: initialLoadAverage,
            processes: initialProcesses,
            onToggleAllDesktopCards: onToggleAllDesktopCards
        )
        super.init()
    }

    /// Opens the main application window switched to `tab`, centering it on first open,
    /// deminiaturizing if minimized, activating the app, and bringing it to the foreground.
    func open(tab: MainWindowTab = .monitor) {
        viewModel.selectedTab = tab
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
        onVisibilityChanged?(true)
    }

    /// Updates live telemetry, Deck settings, rolling 60-sample history, and load average in place
    /// without rebuilding the SwiftUI view hierarchy.
    func update(
        snapshot: SettingsSnapshot,
        historyByMetric: [MetricKind: [Double]],
        loadAverage: LoadAverage
    ) {
        if viewModel.settingsViewModel.snapshot != snapshot {
            viewModel.settingsViewModel.snapshot = snapshot
        }
        if viewModel.historyByMetric != historyByMetric {
            viewModel.historyByMetric = historyByMetric
        }
        if viewModel.loadAverage != loadAverage {
            viewModel.loadAverage = loadAverage
        }
    }

    /// Updates the aggregated process snapshot rendered by the Monitor Dashboard table.
    func updateProcesses(_ processes: [ProcessSummary]) {
        guard viewModel.processes != processes else { return }
        viewModel.processes = processes
    }

    /// Closes the main application window cleanly while retaining it for fast subsequent opens.
    func close() {
        guard let window else { return }
        window.close()
    }

    // MARK: - NSWindowDelegate

    func windowWillClose(_ notification: Notification) {
        onVisibilityChanged?(false)
    }

    func windowDidMiniaturize(_ notification: Notification) {
        onVisibilityChanged?(false)
    }

    func windowDidDeminiaturize(_ notification: Notification) {
        onVisibilityChanged?(true)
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

        created.title = "GlassPulse"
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
        created.appearance = NSAppearance(named: .darkAqua)
        created.delegate = self

        let backdrop = NSVisualEffectView(frame: NSRect(origin: .zero, size: Self.defaultSize))
        backdrop.material = .hudWindow
        backdrop.blendingMode = .behindWindow
        backdrop.state = .followsWindowActiveState
        backdrop.autoresizingMask = [.width, .height]

        let hostingView = NSHostingView(rootView: MonitorDashboardView(viewModel: viewModel))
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
