import AppKit
import GlassPulseCore
import Observation
import SwiftUI

/// Main-actor application coordinator owning live telemetry polling, Deck persistence,
/// Arrange Mode state, and the lifecycle of all desktop Card panels.
@MainActor
@Observable
final class GlassPulseController {
    private let telemetryEngine: TelemetryEngine
    private let deckStore: DeckStore

    private(set) var deck: Deck
    private(set) var isArrangeMode: Bool = false
    private(set) var snapshot: TelemetrySnapshot
    private(set) var hasReceivedLiveSample: Bool = false

    /// Live top-left Screen Points tracked mid-drag so coordinate badges update smoothly
    /// without writing to disk on every pixel moved.
    private(set) var liveDragPoints: [MetricKind: ScreenPoint] = [:]

    /// Fired whenever telemetry or Deck/Arrange state changes so the Menu Bar updates.
    @ObservationIgnored
    var onStatusChanged: (() -> Void)?

    @ObservationIgnored
    private var cardControllers: [MetricKind: DesktopCardWindowController] = [:]
    @ObservationIgnored
    private var arrangeModeBannerController: ArrangeModeBannerController?
    @ObservationIgnored
    private var telemetryTask: Task<Void, Never>?
    @ObservationIgnored
    private var screenObserver: (any NSObjectProtocol)?
    @ObservationIgnored
    private var localEscapeMonitor: Any?
    @ObservationIgnored
    private var globalEscapeMonitor: Any?

    init(
        telemetryEngine: TelemetryEngine = TelemetryEngine(),
        deckStore: DeckStore? = nil
    ) {
        let resolvedStore = deckStore ?? DeckStore(defaultDisplayID: Self.primaryDisplayID())
        self.telemetryEngine = telemetryEngine
        self.deckStore = resolvedStore
        self.deck = resolvedStore.deck
        self.snapshot = Self.placeholderSnapshot()
    }

    // MARK: - Lifecycle

    func start() {
        registerScreenObserver()
        syncAllPanels()
        startTelemetryPolling()
    }

    func stop() {
        telemetryTask?.cancel()
        telemetryTask = nil
        removeEscapeKeyMonitors()
        arrangeModeBannerController?.close()
        arrangeModeBannerController = nil

        if let screenObserver {
            NotificationCenter.default.removeObserver(screenObserver)
            self.screenObserver = nil
        }

        for controller in cardControllers.values {
            controller.close()
        }
        cardControllers.removeAll()
    }

    // MARK: - Computed Readouts

    var menuBarSummaryText: String {
        guard hasReceivedLiveSample else {
            return "--% · --%"
        }
        let cpu = Int(snapshot.sample.cpu.totalPercent.rounded())
        let memory = Int(snapshot.sample.memory.percent.rounded())
        return "\(cpu)% · \(memory)%"
    }

    var menuBarTooltip: String {
        guard hasReceivedLiveSample else {
            return "GlassPulse — Collecting live telemetry…"
        }
        let sample = snapshot.sample
        let cpu = Int(sample.cpu.totalPercent.rounded())
        let memory = Int(sample.memory.percent.rounded())
        let gpu = sample.gpu.isAvailable ? "\(Int(sample.gpu.devicePercent.rounded()))%" : "N/A"
        return "GlassPulse — CPU \(cpu)% · Memory \(memory)% · GPU \(gpu) · \(sample.power.thermalLevel.label)"
    }

    func screenPoint(for metric: MetricKind) -> ScreenPoint {
        if let livePoint = liveDragPoints[metric] {
            return livePoint
        }
        return deck.cards[metric]?.point ?? deckStore.cardLayout(for: metric).point
    }

    func isCardVisible(_ metric: MetricKind) -> Bool {
        deck.cards[metric]?.isVisible ?? deckStore.cardLayout(for: metric).isVisible
    }

    // MARK: - User Actions

    func setArrangeMode(_ active: Bool) {
        guard isArrangeMode != active else { return }
        isArrangeMode = active
        liveDragPoints.removeAll()

        if active {
            installEscapeKeyMonitors()
            syncAllPanels()
            showArrangeModeBanner()
        } else {
            removeEscapeKeyMonitors()
            arrangeModeBannerController?.hide()
            syncAllPanels()
        }

        onStatusChanged?()
    }

    func toggleArrangeMode() {
        setArrangeMode(!isArrangeMode)
    }

    func setFloatOnTop(_ enabled: Bool) {
        deckStore.setFloatOnTop(enabled)
        deck = deckStore.deck
        syncAllPanels()
        onStatusChanged?()
    }

    func setCardVisible(_ metric: MetricKind, isVisible: Bool) {
        deckStore.setCardVisible(metric, isVisible: isVisible)
        deck = deckStore.deck
        liveDragPoints.removeValue(forKey: metric)
        syncPanel(for: metric)
        onStatusChanged?()
    }

    func copyCoordinates(for metric: MetricKind) {
        let formatted = ScreenCoordinateConverter.formatCoordinates(screenPoint(for: metric))
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.setString(formatted, forType: .string)
    }

    @discardableResult
    func saveSpot(for metric: MetricKind) -> Spot {
        let currentPoint = screenPoint(for: metric)
        let bounds = resolvedBounds(for: currentPoint.displayID)
        let clamped = ScreenCoordinateConverter.clamp(currentPoint, cardSize: .standard, in: bounds)
        let spot = deckStore.saveSpot(at: clamped)
        deck = deckStore.deck
        syncAllCardContents()
        onStatusChanged?()
        return spot
    }

    func deleteSpot(id: UUID) {
        deckStore.deleteSpot(id: id)
        deck = deckStore.deck
        syncAllCardContents()
        onStatusChanged?()
    }

    func snapCard(_ metric: MetricKind, toSpotID spotID: UUID) {
        if !isCardVisible(metric) {
            deckStore.setCardVisible(metric, isVisible: true)
            deck = deckStore.deck
        }

        let currentLayout = deck.cards[metric] ?? deckStore.cardLayout(for: metric)
        let currentBounds = resolvedBounds(for: currentLayout.point.displayID)
        let normalizedCurrent = ScreenCoordinateConverter.clamp(
            currentLayout.point,
            cardSize: .standard,
            in: currentBounds
        )
        if normalizedCurrent != currentLayout.point {
            deckStore.moveCard(metric, to: normalizedCurrent, bounds: currentBounds, cardSize: .standard)
            deck = deckStore.deck
        }

        let targetBounds = deck.spots
            .first(where: { $0.id == spotID })
            .map { resolvedBounds(for: $0.point.displayID) }

        _ = deckStore.snapCard(
            metric,
            toSpotID: spotID,
            targetBounds: targetBounds,
            cardSize: .standard
        )
        liveDragPoints.removeAll()
        deck = deckStore.deck
        syncAllPanels()
        onStatusChanged?()
    }

    func resetLayout() {
        deckStore.resetLayout(displayID: Self.primaryDisplayID())
        liveDragPoints.removeAll()
        deck = deckStore.deck
        syncAllPanels()
        onStatusChanged?()
    }

    // MARK: - Telemetry Polling

    private func startTelemetryPolling() {
        telemetryTask?.cancel()
        telemetryTask = Task { @MainActor [weak self] in
            guard let self else { return }

            // Allow a brief delta window after LiveTelemetryProvider.init() primes baseline CPU ticks
            // so the first sample and sparkline entry never record an unprimed 0% / Idle 0% reading.
            do {
                try await Task.sleep(for: .milliseconds(150))
            } catch {
                return
            }

            let initial = await self.telemetryEngine.snapshotOnce()
            guard !Task.isCancelled else { return }
            self.applyTelemetrySnapshot(initial)

            do {
                try await Task.sleep(for: .seconds(1))
            } catch {
                return
            }

            let stream = await self.telemetryEngine.stream(interval: .seconds(1))
            for await nextSnapshot in stream {
                guard !Task.isCancelled else { break }
                self.applyTelemetrySnapshot(nextSnapshot)
            }
        }
    }

    private func applyTelemetrySnapshot(_ newSnapshot: TelemetrySnapshot) {
        snapshot = newSnapshot
        hasReceivedLiveSample = true
        syncAllCardContents()
        onStatusChanged?()
    }

    // MARK: - Desktop Card Panel Synchronization

    private func syncAllPanels() {
        for metric in MetricKind.allCases {
            syncPanel(for: metric)
        }
        if isArrangeMode {
            arrangeModeBannerController?.reposition(on: Self.primaryScreen())
        }
    }

    private func syncPanel(for metric: MetricKind) {
        var layout = deck.cards[metric] ?? deckStore.cardLayout(for: metric)
        guard layout.isVisible else {
            cardControllers[metric]?.hide()
            return
        }

        let bounds = resolvedBounds(for: layout.point.displayID)
        let normalizedPoint = ScreenCoordinateConverter.clamp(
            layout.point,
            cardSize: .standard,
            in: bounds
        )
        if liveDragPoints[metric] == nil, normalizedPoint != layout.point {
            deckStore.moveCard(metric, to: normalizedPoint, bounds: bounds, cardSize: .standard)
            deck = deckStore.deck
            layout = deck.cards[metric] ?? layout
        }

        let origin = ScreenCoordinateConverter.appKitOrigin(
            for: layout.point,
            cardSize: .standard,
            in: bounds
        )
        let appKitOrigin = NSPoint(x: origin.x, y: origin.y)

        let panelController = ensurePanelController(for: metric, initialOrigin: appKitOrigin)
        panelController.applyPresentationMode(
            isArrangeMode: isArrangeMode,
            floatOnTop: deck.floatOnTop
        )

        if liveDragPoints[metric] == nil {
            panelController.setFrameOriginProgrammatically(appKitOrigin)
        }

        updateCardContent(for: metric)
        panelController.show()
    }

    private func syncAllCardContents() {
        for metric in MetricKind.allCases {
            guard isCardVisible(metric), cardControllers[metric] != nil else { continue }
            updateCardContent(for: metric)
        }
    }

    private func updateCardContent(for metric: MetricKind) {
        guard let panelController = cardControllers[metric] else { return }
        let view = makeCardView(for: metric)
        panelController.updateContent(view)
    }

    private func ensurePanelController(
        for metric: MetricKind,
        initialOrigin: NSPoint
    ) -> DesktopCardWindowController {
        if let existing = cardControllers[metric] {
            return existing
        }

        let controller = DesktopCardWindowController(
            metric: metric,
            initialOrigin: initialOrigin,
            rootView: makeCardView(for: metric)
        )
        controller.onFrameDragged = { [weak self] origin, reportedScreen in
            self?.handleCardDragged(metric: metric, origin: origin, reportedScreen: reportedScreen)
        }
        controller.onFrameDragEnded = { [weak self] origin, reportedScreen in
            self?.handleCardDragEnded(metric: metric, origin: origin, reportedScreen: reportedScreen)
        }
        controller.onEscapePressed = { [weak self] in
            self?.setArrangeMode(false)
        }
        cardControllers[metric] = controller
        return controller
    }

    private func makeCardView(for metric: MetricKind) -> GlassCardView {
        let actions = CardActionHandlers(
            onCopyCoordinates: { [weak self] in
                self?.copyCoordinates(for: metric)
            },
            onSaveSpot: { [weak self] in
                _ = self?.saveSpot(for: metric)
            },
            onSnapToSpot: { [weak self] spotID in
                self?.snapCard(metric, toSpotID: spotID)
            }
        )

        return GlassCardView(
            metric: metric,
            sample: snapshot.sample,
            history: snapshot.history.values(for: metric),
            screenPoint: screenPoint(for: metric),
            isArrangeMode: isArrangeMode,
            spots: deck.spots,
            actions: actions
        )
    }

    // MARK: - Interactive Drag Handling

    private func handleCardDragged(
        metric: MetricKind,
        origin: NSPoint,
        reportedScreen: NSScreen?
    ) {
        let bounds = boundsForDrag(origin: origin, reportedScreen: reportedScreen)
        let clampedPoint = ScreenCoordinateConverter.screenPoint(
            fromAppKitOriginX: origin.x,
            originY: origin.y,
            cardSize: .standard,
            in: bounds
        )

        guard liveDragPoints[metric] != clampedPoint else { return }
        liveDragPoints[metric] = clampedPoint
        updateCardContent(for: metric)
    }

    private func handleCardDragEnded(
        metric: MetricKind,
        origin: NSPoint,
        reportedScreen: NSScreen?
    ) {
        let bounds = boundsForDrag(origin: origin, reportedScreen: reportedScreen)
        let clampedPoint = ScreenCoordinateConverter.screenPoint(
            fromAppKitOriginX: origin.x,
            originY: origin.y,
            cardSize: .standard,
            in: bounds
        )

        liveDragPoints.removeValue(forKey: metric)
        deckStore.moveCard(metric, to: clampedPoint, bounds: bounds, cardSize: .standard)
        deck = deckStore.deck

        let clampedOrigin = ScreenCoordinateConverter.appKitOrigin(
            for: clampedPoint,
            cardSize: .standard,
            in: bounds
        )
        cardControllers[metric]?.setFrameOriginProgrammatically(
            NSPoint(x: clampedOrigin.x, y: clampedOrigin.y)
        )
        updateCardContent(for: metric)
        onStatusChanged?()
    }

    // MARK: - Display Mapping & Observers

    private func registerScreenObserver() {
        guard screenObserver == nil else { return }
        screenObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.syncAllPanels()
            }
        }
    }

    private func showArrangeModeBanner() {
        let bannerController = arrangeModeBannerController ?? {
            let created = ArrangeModeBannerController { [weak self] in
                self?.setArrangeMode(false)
            }
            self.arrangeModeBannerController = created
            return created
        }()
        bannerController.show(on: Self.primaryScreen())
    }

    private func installEscapeKeyMonitors() {
        if localEscapeMonitor == nil {
            localEscapeMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
                guard let self, self.isArrangeMode else { return event }
                if event.keyCode == 53 { // Escape key
                    self.setArrangeMode(false)
                    return nil
                }
                return event
            }
        }

        if globalEscapeMonitor == nil {
            globalEscapeMonitor = NSEvent.addGlobalMonitorForEvents(matching: .keyDown) { [weak self] event in
                guard event.keyCode == 53 else { return } // Escape key
                Task { @MainActor [weak self] in
                    guard let self, self.isArrangeMode else { return }
                    self.setArrangeMode(false)
                }
            }
        }
    }

    private func removeEscapeKeyMonitors() {
        if let localEscapeMonitor {
            NSEvent.removeMonitor(localEscapeMonitor)
            self.localEscapeMonitor = nil
        }
        if let globalEscapeMonitor {
            NSEvent.removeMonitor(globalEscapeMonitor)
            self.globalEscapeMonitor = nil
        }
    }

    static func primaryScreen() -> NSScreen? {
        NSScreen.screens.first ?? NSScreen.main
    }

    static func displayID(for screen: NSScreen) -> String {
        if let screenNumber = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber {
            return String(screenNumber.uint32Value)
        }
        return "main"
    }

    static func displayBounds(for screen: NSScreen) -> DisplayBounds {
        let visible = screen.visibleFrame
        return DisplayBounds(
            displayID: displayID(for: screen),
            visibleMinX: visible.minX,
            visibleMinY: visible.minY,
            visibleWidth: visible.width,
            visibleHeight: visible.height
        )
    }

    static func primaryDisplayID() -> String {
        guard let screen = primaryScreen() else {
            return "main"
        }
        return displayID(for: screen)
    }

    private func resolvedBounds(for displayID: String) -> DisplayBounds {
        if let exact = NSScreen.screens.first(where: { Self.displayID(for: $0) == displayID }) {
            return Self.displayBounds(for: exact)
        }
        if let fallback = Self.primaryScreen() {
            return Self.displayBounds(for: fallback)
        }
        return DisplayBounds(
            displayID: displayID,
            visibleMinX: 0,
            visibleMinY: 0,
            visibleWidth: 1440,
            visibleHeight: 900
        )
    }

    private func boundsForDrag(origin: NSPoint, reportedScreen: NSScreen?) -> DisplayBounds {
        let center = NSPoint(
            x: origin.x + CardMetrics.width * 0.5,
            y: origin.y + CardMetrics.height * 0.5
        )
        if let containingScreen = NSScreen.screens.first(where: { $0.frame.contains(center) }) {
            return Self.displayBounds(for: containingScreen)
        }
        if let reportedScreen {
            return Self.displayBounds(for: reportedScreen)
        }
        if let fallback = Self.primaryScreen() {
            return Self.displayBounds(for: fallback)
        }
        return DisplayBounds(
            displayID: "main",
            visibleMinX: 0,
            visibleMinY: 0,
            visibleWidth: 1440,
            visibleHeight: 900
        )
    }

    private static func placeholderSnapshot() -> TelemetrySnapshot {
        let sample = TelemetrySample(
            timestamp: Date(),
            cpu: CPUMetrics.zero(coreCount: ProcessInfo.processInfo.processorCount),
            memory: .zero,
            gpu: .unavailable,
            power: PowerThermalMetrics(
                batteryPercent: nil,
                isCharging: false,
                isExternalPowerConnected: false,
                temperatureCelsius: nil,
                systemPowerWatts: nil,
                adapterWatts: nil,
                thermalLevel: ThermalLevel(processThermalState: ProcessInfo.processInfo.thermalState)
            )
        )
        return TelemetrySnapshot(sample: sample, history: TelemetryHistory())
    }
}
