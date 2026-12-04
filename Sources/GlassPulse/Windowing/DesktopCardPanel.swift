import AppKit
import GlassPulseCore
import SwiftUI

/// Borderless, non-activating AppKit panel that hosts a single frosted-glass desktop Card.
/// Pins locked Cards just above the desktop wallpaper across all Spaces as click-through panels,
/// elevates them when Float on Top is enabled, and unlocks them for smooth dragging in Arrange Mode.
@MainActor
final class DesktopCardPanel: NSPanel {
    /// Window level placing locked Cards directly above desktop icons/wallpaper.
    static var desktopPinnedLevel: NSWindow.Level {
        NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.desktopIconWindow)) + 1)
    }

    let metric: MetricKind

    /// Fired continuously while the user interactively drags the panel in Arrange Mode.
    var onFrameDragged: ((NSPoint, NSScreen?) -> Void)?

    /// Fired once when an interactive drag settles so the coordinator can persist the final Screen Point.
    var onFrameDragEnded: ((NSPoint, NSScreen?) -> Void)?

    /// Fired when Escape is pressed while this Card panel is key in Arrange Mode.
    var onEscapePressed: (() -> Void)?

    private var isArrangeModeActive = false
    private var isSuppressingMoveCallbacks = false
    private var isTrackingInteractiveDrag = false
    private var didMoveDuringInteractiveDrag = false
    private var fallbackDragEndTask: Task<Void, Never>?

    init(metric: MetricKind, contentRect: NSRect) {
        self.metric = metric
        super.init(
            contentRect: contentRect,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        configurePanel()
    }

    private func configurePanel() {
        isOpaque = false
        backgroundColor = .clear
        hasShadow = true
        isReleasedWhenClosed = false
        hidesOnDeactivate = false
        canHide = false
        animationBehavior = .none
        collectionBehavior = [
            .canJoinAllSpaces,
            .stationary,
            .ignoresCycle,
            .fullScreenAuxiliary,
        ]
        applyPresentationMode(isArrangeMode: false, floatOnTop: false)
    }

    override var canBecomeKey: Bool {
        isArrangeModeActive
    }

    override var canBecomeMain: Bool {
        false
    }

    override func cancelOperation(_ sender: Any?) {
        guard isArrangeModeActive else { return }
        onEscapePressed?()
    }

    override func keyDown(with event: NSEvent) {
        if isArrangeModeActive, event.keyCode == 53 { // Escape key
            onEscapePressed?()
            return
        }
        super.keyDown(with: event)
    }

    /// Updates window level, click-through behavior, and interactive dragging for the current Deck state.
    func applyPresentationMode(isArrangeMode: Bool, floatOnTop: Bool) {
        isArrangeModeActive = isArrangeMode
        alphaValue = 1.0

        if isArrangeMode {
            level = .floating
            ignoresMouseEvents = false
            isMovableByWindowBackground = true
        } else {
            if isKeyWindow {
                resignKey()
            }
            level = floatOnTop ? .floating : Self.desktopPinnedLevel
            ignoresMouseEvents = true
            isMovableByWindowBackground = false
        }
    }

    /// Repositions the panel programmatically without triggering interactive drag feedback callbacks.
    func setFrameOriginProgrammatically(_ origin: NSPoint) {
        let current = frame.origin
        if abs(current.x - origin.x) < 0.5 && abs(current.y - origin.y) < 0.5 {
            return
        }
        isSuppressingMoveCallbacks = true
        defer { isSuppressingMoveCallbacks = false }
        setFrameOrigin(origin)
    }

    /// Detects interactive mouse-background drag completion cleanly without leaking AppKit tracking state.
    override func sendEvent(_ event: NSEvent) {
        guard isArrangeModeActive, event.type == .leftMouseDown else {
            super.sendEvent(event)
            return
        }

        isTrackingInteractiveDrag = true
        didMoveDuringInteractiveDrag = false
        fallbackDragEndTask?.cancel()
        fallbackDragEndTask = nil

        super.sendEvent(event)

        let moved = didMoveDuringInteractiveDrag
        isTrackingInteractiveDrag = false
        didMoveDuringInteractiveDrag = false

        if moved {
            onFrameDragEnded?(frame.origin, screen)
        }
    }

    /// Invoked by `DesktopCardWindowController` when AppKit reports `windowDidMove`.
    fileprivate func handleWindowDidMove() {
        guard !isSuppressingMoveCallbacks, isArrangeModeActive else {
            return
        }

        let origin = frame.origin
        let currentScreen = screen
        onFrameDragged?(origin, currentScreen)

        if isTrackingInteractiveDrag {
            didMoveDuringInteractiveDrag = true
        } else {
            // Fallback debounce if a window move occurs outside a leftMouseDown tracking loop.
            fallbackDragEndTask?.cancel()
            fallbackDragEndTask = Task { @MainActor [weak self] in
                try? await Task.sleep(for: .milliseconds(180))
                guard !Task.isCancelled, let self else { return }
                self.onFrameDragEnded?(self.frame.origin, self.screen)
            }
        }
    }

    deinit {
        fallbackDragEndTask?.cancel()
    }
}

/// Owns a single `DesktopCardPanel` and its `NSHostingView`, enabling live SwiftUI updates
/// without recreating the panel and forwarding user drag events cleanly.
@MainActor
final class DesktopCardWindowController: NSObject, NSWindowDelegate {
    let metric: MetricKind
    let panel: DesktopCardPanel

    var onFrameDragged: ((NSPoint, NSScreen?) -> Void)? {
        didSet {
            panel.onFrameDragged = onFrameDragged
        }
    }

    var onFrameDragEnded: ((NSPoint, NSScreen?) -> Void)? {
        didSet {
            panel.onFrameDragEnded = onFrameDragEnded
        }
    }

    var onEscapePressed: (() -> Void)? {
        didSet {
            panel.onEscapePressed = onEscapePressed
        }
    }

    var isVisible: Bool {
        panel.isVisible
    }

    private let hostingView: CardHostingView

    init<Content: View>(
        metric: MetricKind,
        initialOrigin: NSPoint = .zero,
        rootView: Content
    ) {
        self.metric = metric
        let rect = NSRect(origin: initialOrigin, size: CardMetrics.size)
        self.panel = DesktopCardPanel(metric: metric, contentRect: rect)
        self.hostingView = CardHostingView(rootView: AnyView(rootView))
        super.init()

        hostingView.frame = NSRect(origin: .zero, size: CardMetrics.size)
        hostingView.autoresizingMask = [.width, .height]
        hostingView.wantsLayer = true
        hostingView.layer?.backgroundColor = NSColor.clear.cgColor

        panel.contentView = hostingView
        panel.delegate = self
    }

    /// Updates the SwiftUI root view in place without recreating the underlying `NSPanel`.
    func updateContent<Content: View>(_ view: Content) {
        updateContent(AnyView(view))
    }

    /// Updates the type-erased SwiftUI root view in place without recreating the underlying `NSPanel`.
    func updateContent(_ view: AnyView) {
        hostingView.rootView = view
    }

    func applyPresentationMode(isArrangeMode: Bool, floatOnTop: Bool) {
        panel.applyPresentationMode(isArrangeMode: isArrangeMode, floatOnTop: floatOnTop)
        hostingView.isArrangeModeActive = isArrangeMode
    }

    func setFrameOriginProgrammatically(_ origin: NSPoint) {
        panel.setFrameOriginProgrammatically(origin)
    }

    func show() {
        panel.orderFrontRegardless()
        panel.invalidateShadow()
    }

    func hide() {
        panel.orderOut(nil)
    }

    func close() {
        panel.delegate = nil
        panel.orderOut(nil)
        panel.close()
    }

    // MARK: - NSWindowDelegate

    func windowDidMove(_ notification: Notification) {
        panel.handleWindowDidMove()
    }
}

/// Hosting view subclass that presents an `.openHand` drag cursor across unlocked Cards
/// in Arrange Mode using leak-free AppKit cursor rects.
private final class CardHostingView: NSHostingView<AnyView> {
    var isArrangeModeActive = false {
        didSet {
            if oldValue != isArrangeModeActive {
                window?.invalidateCursorRects(for: self)
            }
        }
    }

    override func resetCursorRects() {
        super.resetCursorRects()
        if isArrangeModeActive {
            addCursorRect(bounds, cursor: .openHand)
        }
    }
}
