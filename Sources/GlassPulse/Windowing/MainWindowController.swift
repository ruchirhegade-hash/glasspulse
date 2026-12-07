import AppKit
import GlassPulseCore
import SwiftUI

/// Owns and manages the single reusable native macOS application window for GlassPulse,
/// hosting both the live Monitor Dashboard and the embedded Settings tab over a frosted
/// monochrome vibrancy backdrop.
@MainActor
final class MainWindowController: NSObject, NSWindowDelegate {
    private static let defaultSize = NSSize(width: 560, height: 840)
    private static let minimumSize = NSSize(width: 260, height: 380)

    /// Invoked whenever the window becomes visible or hidden/minimized.
    var onVisibilityChanged: ((Bool) -> Void)?

    private let viewModel: MainWindowViewModel
    private var window: NSWindow?
    private var visualEffectView: NSVisualEffectView?
    private var currentWindowOpacity: Double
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
        self.currentWindowOpacity = AppearanceSettings.clampOpacity(
            initialSnapshot.deck.appearance.windowOpacity
        )
        super.init()
    }

    /// Opens the main application window switched to `tab`, centering it on first open,
    /// deminiaturizing if minimized, activating the app, and bringing it to the foreground.
    func open(tab: MainWindowTab = .monitor) {
        viewModel.selectedTab = tab
        let targetWindow = ensureWindow()
        applyWindowOpacity(viewModel.snapshot.deck.appearance.windowOpacity)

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

    /// Applies decoupled App Window Opacity to the frosted-glass vibrancy backdrop and
    /// window drop shadow without dimming SwiftUI foreground typography.
    func applyWindowOpacity(_ opacity: Double) {
        let resolvedOpacity = AppearanceSettings.clampOpacity(opacity)
        currentWindowOpacity = resolvedOpacity

        if let visualEffectView {
            visualEffectView.alphaValue = CGFloat(resolvedOpacity)
            visualEffectView.isHidden = resolvedOpacity <= AppearanceSettings.backdropHideThreshold
        }

        if let window {
            let shouldShowShadow = resolvedOpacity > 0.08
            if window.hasShadow != shouldShowShadow {
                window.hasShadow = shouldShowShadow
                window.invalidateShadow()
            }
        }
    }

    /// Updates live telemetry, Deck settings, rolling 60-sample history, and load average in place
    /// without rebuilding the SwiftUI view hierarchy.
    func update(
        snapshot: SettingsSnapshot,
        historyByMetric: [MetricKind: [Double]],
        loadAverage: LoadAverage
    ) {
        let resolvedOpacity = AppearanceSettings.clampOpacity(snapshot.deck.appearance.windowOpacity)
        if viewModel.settingsViewModel.snapshot != snapshot {
            viewModel.settingsViewModel.snapshot = snapshot
        }
        if abs(currentWindowOpacity - resolvedOpacity) >= 0.0005 {
            applyWindowOpacity(resolvedOpacity)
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

        let container = NSView(frame: NSRect(origin: .zero, size: Self.defaultSize))
        container.wantsLayer = true
        container.layer?.backgroundColor = NSColor.clear.cgColor

        let backdrop = NSVisualEffectView(frame: container.bounds)
        backdrop.material = .hudWindow
        backdrop.blendingMode = .behindWindow
        backdrop.state = .active
        backdrop.autoresizingMask = [.width, .height]

        let hostingView = NSHostingView(rootView: MonitorDashboardView(viewModel: viewModel))
        hostingView.sizingOptions = []
        hostingView.translatesAutoresizingMaskIntoConstraints = false
        hostingView.wantsLayer = true
        hostingView.layer?.backgroundColor = NSColor.clear.cgColor

        container.addSubview(backdrop)
        container.addSubview(hostingView)
        NSLayoutConstraint.activate([
            hostingView.leadingAnchor.constraint(equalTo: container.leadingAnchor),
            hostingView.trailingAnchor.constraint(equalTo: container.trailingAnchor),
            hostingView.topAnchor.constraint(equalTo: container.topAnchor),
            hostingView.bottomAnchor.constraint(equalTo: container.bottomAnchor),
        ])

        created.contentView = container
        self.visualEffectView = backdrop
        self.window = created
        applyWindowOpacity(currentWindowOpacity)
        return created
    }
}
