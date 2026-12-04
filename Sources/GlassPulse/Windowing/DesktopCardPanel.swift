import AppKit
import GlassPulseCore
import SwiftUI

/// Borderless, non-activating AppKit panel that hosts a single frosted-glass desktop Card.
/// Pins locked Cards just above the desktop wallpaper across all Spaces as click-through panels,
/// elevates them when Float on Top is enabled, and unlocks them for smooth dragging and
/// bottom-right corner resizing in Arrange Mode.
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

    /// Fired continuously while the user interactively drag-resizes the panel from its bottom-right corner.
    var onFrameResized: ((NSRect, NSScreen?) -> Void)?

    /// Fired once when an interactive resize settles so the coordinator can persist the final Card size and Screen Point.
    var onFrameResizeEnded: ((NSRect, NSScreen?) -> Void)?

    /// Fired when Escape is pressed while this Card panel is key in Arrange Mode.
    var onEscapePressed: (() -> Void)?

    fileprivate var resizeHitAreaProvider: ((NSPoint) -> Bool)?

    private var isArrangeModeActive = false
    private var isSuppressingMoveCallbacks = false
    private var isTrackingInteractiveDrag = false
    private var isResizingInteractively = false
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
        minSize = NSSize(width: CardSize.minimum.width, height: CardSize.minimum.height)
        maxSize = NSSize(width: CardSize.maximum.width, height: CardSize.maximum.height)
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
            isResizingInteractively = false
            level = floatOnTop ? .floating : Self.desktopPinnedLevel
            ignoresMouseEvents = true
            isMovableByWindowBackground = false
        }
    }

    /// Repositions the panel programmatically without triggering interactive drag or resize callbacks.
    func setFrameOriginProgrammatically(_ origin: NSPoint) {
        let current = frame.origin
        if abs(current.x - origin.x) < 0.5 && abs(current.y - origin.y) < 0.5 {
            return
        }
        isSuppressingMoveCallbacks = true
        defer { isSuppressingMoveCallbacks = false }
        setFrameOrigin(origin)
    }

    /// Repositions and resizes the panel programmatically without triggering drag or resize feedback loops.
    func setFrameProgrammatically(origin: NSPoint, size: NSSize) {
        let clamped = CardSize(width: Double(size.width), height: Double(size.height)).clamped()
        let targetFrame = NSRect(
            origin: origin,
            size: NSSize(width: clamped.width, height: clamped.height)
        )
        let current = frame
        if abs(current.origin.x - targetFrame.origin.x) < 0.5,
           abs(current.origin.y - targetFrame.origin.y) < 0.5,
           abs(current.size.width - targetFrame.size.width) < 0.5,
           abs(current.size.height - targetFrame.size.height) < 0.5
        {
            return
        }

        isSuppressingMoveCallbacks = true
        defer { isSuppressingMoveCallbacks = false }
        setFrame(targetFrame, display: true)
        invalidateShadow()
    }

    /// Detects interactive mouse-background drag completion cleanly without colliding with corner resizing.
    override func sendEvent(_ event: NSEvent) {
        guard isArrangeModeActive, event.type == .leftMouseDown else {
            super.sendEvent(event)
            return
        }

        // Let the bottom-right resize handle own mouse events in its hit area cleanly.
        if resizeHitAreaProvider?(event.locationInWindow) == true {
            super.sendEvent(event)
            return
        }

        isTrackingInteractiveDrag = true
        didMoveDuringInteractiveDrag = false
        fallbackDragEndTask?.cancel()
        fallbackDragEndTask = nil

        super.sendEvent(event)

        let moved = didMoveDuringInteractiveDrag && !isResizingInteractively
        isTrackingInteractiveDrag = false
        didMoveDuringInteractiveDrag = false

        if moved {
            onFrameDragEnded?(frame.origin, screen)
        }
    }

    /// Invoked by `DesktopCardWindowController` when AppKit reports `windowDidMove`.
    fileprivate func handleWindowDidMove() {
        guard !isSuppressingMoveCallbacks, !isResizingInteractively, isArrangeModeActive else {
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
                guard !Task.isCancelled, let self, !self.isResizingInteractively else { return }
                self.onFrameDragEnded?(self.frame.origin, self.screen)
            }
        }
    }

    fileprivate func beginInteractiveResize() {
        fallbackDragEndTask?.cancel()
        fallbackDragEndTask = nil
        isResizingInteractively = true
        didMoveDuringInteractiveDrag = false
    }

    fileprivate func applyInteractiveResizeFrame(_ newFrame: NSRect) -> Bool {
        let current = frame
        if abs(current.origin.x - newFrame.origin.x) < 0.5,
           abs(current.origin.y - newFrame.origin.y) < 0.5,
           abs(current.size.width - newFrame.size.width) < 0.5,
           abs(current.size.height - newFrame.size.height) < 0.5
        {
            return false
        }

        isSuppressingMoveCallbacks = true
        defer { isSuppressingMoveCallbacks = false }
        setFrame(newFrame, display: true)
        onFrameResized?(frame, screen)
        return true
    }

    fileprivate func endInteractiveResize(didResize: Bool) {
        isResizingInteractively = false
        invalidateShadow()
        if didResize {
            onFrameResizeEnded?(frame, screen)
        }
    }

    deinit {
        fallbackDragEndTask?.cancel()
    }
}

/// Owns a single `DesktopCardPanel`, its `NSHostingView`, and its Arrange Mode bottom-right
/// resize handle, enabling live SwiftUI updates without recreating the panel and forwarding
/// user drag and resize events cleanly.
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

    var onFrameResized: ((NSRect, NSScreen?) -> Void)? {
        didSet {
            panel.onFrameResized = onFrameResized
        }
    }

    var onFrameResizeEnded: ((NSRect, NSScreen?) -> Void)? {
        didSet {
            panel.onFrameResizeEnded = onFrameResizeEnded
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

    private let containerView: CardContainerView
    private let hostingView: CardHostingView
    private let resizeHandleView: CardResizeHandleView

    init<Content: View>(
        metric: MetricKind,
        initialOrigin: NSPoint = .zero,
        initialSize: NSSize = CardMetrics.size,
        rootView: Content
    ) {
        self.metric = metric
        let clampedInitial = CardSize(
            width: Double(initialSize.width),
            height: Double(initialSize.height)
        ).clamped()
        let resolvedSize = NSSize(width: clampedInitial.width, height: clampedInitial.height)
        let rect = NSRect(origin: initialOrigin, size: resolvedSize)

        self.panel = DesktopCardPanel(metric: metric, contentRect: rect)
        self.hostingView = CardHostingView(rootView: AnyView(rootView))
        self.resizeHandleView = CardResizeHandleView()
        self.containerView = CardContainerView(
            frame: NSRect(origin: .zero, size: resolvedSize),
            hostingView: hostingView,
            resizeHandleView: resizeHandleView
        )
        super.init()

        hostingView.sizingOptions = []
        hostingView.wantsLayer = true
        hostingView.layer?.backgroundColor = NSColor.clear.cgColor

        panel.contentView = containerView
        panel.delegate = self
        panel.resizeHitAreaProvider = { [weak resizeHandleView] windowPoint in
            guard let handle = resizeHandleView, !handle.isHidden else { return false }
            let localPoint = handle.convert(windowPoint, from: nil)
            return handle.bounds.contains(localPoint)
        }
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
        resizeHandleView.isArrangeModeActive = isArrangeMode
    }

    func setFrameOriginProgrammatically(_ origin: NSPoint) {
        panel.setFrameOriginProgrammatically(origin)
    }

    func setFrameProgrammatically(origin: NSPoint, size: NSSize) {
        panel.setFrameProgrammatically(origin: origin, size: size)
    }

    func show() {
        panel.orderFrontRegardless()
        panel.invalidateShadow()
    }

    func hide() {
        panel.orderOut(nil)
    }

    func close() {
        panel.resizeHitAreaProvider = nil
        panel.delegate = nil
        panel.orderOut(nil)
        panel.close()
    }

    // MARK: - NSWindowDelegate

    func windowDidMove(_ notification: Notification) {
        panel.handleWindowDidMove()
    }
}

/// Transparent container view keeping the SwiftUI hosting view full-bleed and pinning
/// the Arrange Mode bottom-right resize handle cleanly above SwiftUI content.
private final class CardContainerView: NSView {
    private let hostingView: CardHostingView
    private let resizeHandleView: CardResizeHandleView

    init(
        frame: NSRect,
        hostingView: CardHostingView,
        resizeHandleView: CardResizeHandleView
    ) {
        self.hostingView = hostingView
        self.resizeHandleView = resizeHandleView
        super.init(frame: frame)

        wantsLayer = true
        layer?.backgroundColor = NSColor.clear.cgColor
        autoresizingMask = [.width, .height]

        hostingView.frame = bounds
        hostingView.autoresizingMask = [.width, .height]
        addSubview(hostingView)

        resizeHandleView.frame = Self.resizeHandleFrame(in: bounds)
        resizeHandleView.autoresizingMask = [.minXMargin, .maxYMargin]
        addSubview(resizeHandleView, positioned: .above, relativeTo: hostingView)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    override func layout() {
        super.layout()
        hostingView.frame = bounds
        resizeHandleView.frame = Self.resizeHandleFrame(in: bounds)
        window?.invalidateCursorRects(for: hostingView)
        window?.invalidateCursorRects(for: resizeHandleView)
    }

    private static func resizeHandleFrame(in bounds: NSRect) -> NSRect {
        let handleSize = CardResizeHandleView.hitSize
        return NSRect(
            x: max(0, bounds.width - handleSize),
            y: 0,
            width: handleSize,
            height: handleSize
        )
    }
}

/// Hosting view subclass that presents an `.openHand` drag cursor across unlocked Cards
/// in Arrange Mode using leak-free AppKit cursor rects, leaving the bottom-right resize
/// handle area clear for its own diagonal resize cursor.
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
        guard isArrangeModeActive else { return }

        let handleSize = CardResizeHandleView.hitSize
        let upperRect = NSRect(
            x: 0,
            y: handleSize,
            width: bounds.width,
            height: max(0, bounds.height - handleSize)
        )
        let lowerLeftRect = NSRect(
            x: 0,
            y: 0,
            width: max(0, bounds.width - handleSize),
            height: min(handleSize, bounds.height)
        )

        if upperRect.width > 0, upperRect.height > 0 {
            addCursorRect(upperRect, cursor: .openHand)
        }
        if lowerLeftRect.width > 0, lowerLeftRect.height > 0 {
            addCursorRect(lowerLeftRect, cursor: .openHand)
        }
    }
}

/// Subtle monochrome bottom-right resize grip active exclusively in Arrange Mode.
/// Keeps the Card's top-left corner fixed while clamping dimensions to `CardSize.minimum...maximum`
/// and keeping the resized Card inside the active display's `visibleFrame`.
@MainActor
private final class CardResizeHandleView: NSView {
    static let hitSize: CGFloat = 16

    private struct ResizeSession {
        let initialMouseLocation: NSPoint
        let initialFrame: NSRect
        let visibleFrame: NSRect?
        var didResize: Bool
    }

    var isArrangeModeActive = false {
        didSet {
            isHidden = !isArrangeModeActive
            if !isArrangeModeActive {
                isHovering = false
                isDragging = false
                activeSession = nil
            }
            window?.invalidateCursorRects(for: self)
            needsDisplay = true
        }
    }

    private var isHovering = false
    private var isDragging = false
    private var activeSession: ResizeSession?
    private var hoverTrackingArea: NSTrackingArea?

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        isHidden = true
        wantsLayer = true
        layer?.backgroundColor = NSColor.clear.cgColor
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    override var mouseDownCanMoveWindow: Bool {
        false
    }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool {
        isArrangeModeActive
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let hoverTrackingArea {
            removeTrackingArea(hoverTrackingArea)
        }
        let area = NSTrackingArea(
            rect: bounds,
            options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect],
            owner: self,
            userInfo: nil
        )
        addTrackingArea(area)
        hoverTrackingArea = area
    }

    override func resetCursorRects() {
        super.resetCursorRects()
        guard isArrangeModeActive, !isHidden else { return }
        let cursor: NSCursor
        if #available(macOS 15.0, *) {
            cursor = .frameResize(position: .bottomRight, directions: .all)
        } else {
            cursor = .crosshair
        }
        addCursorRect(bounds, cursor: cursor)
    }

    override func mouseEntered(with event: NSEvent) {
        guard isArrangeModeActive else { return }
        isHovering = true
        needsDisplay = true
    }

    override func mouseExited(with event: NSEvent) {
        isHovering = false
        needsDisplay = true
    }

    override func mouseDown(with event: NSEvent) {
        guard isArrangeModeActive, let panel = window as? DesktopCardPanel else {
            return
        }

        let startFrame = panel.frame
        let activeScreen = panel.screen
            ?? NSScreen.screens.first(where: { $0.frame.intersects(startFrame) })
            ?? NSScreen.main
            ?? NSScreen.screens.first

        activeSession = ResizeSession(
            initialMouseLocation: NSEvent.mouseLocation,
            initialFrame: startFrame,
            visibleFrame: activeScreen?.visibleFrame,
            didResize: false
        )
        isDragging = true
        needsDisplay = true
        panel.beginInteractiveResize()
    }

    override func mouseDragged(with event: NSEvent) {
        guard isArrangeModeActive,
              var session = activeSession,
              let panel = window as? DesktopCardPanel
        else {
            return
        }

        let currentMouse = NSEvent.mouseLocation
        let deltaX = currentMouse.x - session.initialMouseLocation.x
        // AppKit global coordinates increase upward, so dragging downward decreases Y and grows height.
        let deltaYDown = session.initialMouseLocation.y - currentMouse.y

        let rawWidth = session.initialFrame.width + deltaX
        let rawHeight = session.initialFrame.height + deltaYDown

        var clampedSize = CardSize(width: Double(rawWidth), height: Double(rawHeight)).clamped()
        let anchorMinX = session.initialFrame.minX
        let anchorTopY = session.initialFrame.maxY

        var originX = anchorMinX
        var originY = anchorTopY - CGFloat(clampedSize.height)

        if let visible = session.visibleFrame {
            let maxWidthInVisible = max(CardSize.minimum.width, Double(visible.maxX - anchorMinX))
            let maxHeightInVisible = max(CardSize.minimum.height, Double(anchorTopY - visible.minY))

            let fittedWidth = min(clampedSize.width, floor(maxWidthInVisible))
            let fittedHeight = min(clampedSize.height, floor(maxHeightInVisible))
            clampedSize = CardSize(width: fittedWidth, height: fittedHeight).clamped()

            let widthCG = CGFloat(clampedSize.width)
            let heightCG = CGFloat(clampedSize.height)

            // Keep top-left corner fixed whenever it fits inside visibleFrame; otherwise clamp safely inside bounds.
            originX = min(anchorMinX, visible.maxX - widthCG)
            originX = max(visible.minX, originX)

            originY = anchorTopY - heightCG
            originY = max(visible.minY, min(originY, visible.maxY - heightCG))
        }

        let targetFrame = NSRect(
            x: originX.rounded(),
            y: originY.rounded(),
            width: CGFloat(clampedSize.width),
            height: CGFloat(clampedSize.height)
        )

        if panel.applyInteractiveResizeFrame(targetFrame) {
            session.didResize = true
            activeSession = session
        }
    }

    override func mouseUp(with event: NSEvent) {
        guard let session = activeSession, let panel = window as? DesktopCardPanel else {
            isDragging = false
            needsDisplay = true
            return
        }

        activeSession = nil
        isDragging = false
        needsDisplay = true
        panel.endInteractiveResize(didResize: session.didResize)
    }

    override func draw(_ dirtyRect: NSRect) {
        guard isArrangeModeActive, !isHidden else { return }

        // Crisp neutral monochrome diagonal grip ticks nestled inside the Card's rounded bottom-right corner.
        let alpha: CGFloat = isDragging ? 0.92 : (isHovering ? 0.80 : 0.52)
        NSColor.white.withAlphaComponent(alpha).setStroke()

        let path = NSBezierPath()
        path.lineCapStyle = .round
        path.lineWidth = 1.25

        // Inner longer diagonal line (bottom-left to top-right inside 16×16 non-flipped bounds)
        path.move(to: NSPoint(x: 5.0, y: 5.0))
        path.line(to: NSPoint(x: 11.0, y: 11.0))

        // Outer shorter diagonal line parallel to the bottom-right corner bevel
        path.move(to: NSPoint(x: 8.5, y: 4.5))
        path.line(to: NSPoint(x: 11.5, y: 7.5))

        path.stroke()
    }
}
