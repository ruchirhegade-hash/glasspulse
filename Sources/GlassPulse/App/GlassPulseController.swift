import AppKit
import GlassPulseCore
import Observation
import SwiftUI

/// Main-actor application coordinator owning live telemetry polling, live process polling,
/// Deck persistence, Arrange Mode state, the unified GlassPulse application window,
/// the LaunchAgent Supervisor, and all desktop Card panels.
@MainActor
@Observable
final class GlassPulseController {
    private let telemetryEngine: TelemetryEngine
    private let processProvider: LiveProcessProvider
    private let deckStore: DeckStore
    private let supervisorManager: SupervisorManager

    private(set) var deck: Deck
    private(set) var isArrangeMode: Bool = false
    private(set) var snapshot: TelemetrySnapshot
    private(set) var loadAverage: LoadAverage
    private(set) var processes: [ProcessSummary] = []
    private(set) var hasReceivedLiveSample: Bool = false
    private(set) var supervisorStatus: SupervisorStatus
    private(set) var supervisorError: String?

    /// Live top-left Screen Points tracked mid-drag or mid-resize so coordinate badges update smoothly
    /// without writing to disk on every pixel moved.
    private(set) var activeDragPoints: [MetricKind: ScreenPoint] = [:]

    /// Live Card dimensions tracked mid-resize so size badges and layouts update smoothly
    /// without writing to disk on every pixel resized.
    private(set) var activeResizeSizes: [MetricKind: CardSize] = [:]

    /// Fired whenever telemetry, Deck, Arrange Mode, or Supervisor state changes so the Menu Bar updates.
    @ObservationIgnored
    var onStatusChanged: (() -> Void)?

    /// Fired before opening the main window when the Menu Bar popover should close cleanly.
    @ObservationIgnored
    var onRequestClosePopover: (() -> Void)?

    /// Optional quit hook used by the Settings footer action.
    @ObservationIgnored
    var onQuit: (() -> Void)?

    @ObservationIgnored
    private var cardControllers: [MetricKind: DesktopCardWindowController] = [:]
    @ObservationIgnored
    private var arrangeModeBannerController: ArrangeModeBannerController?
    @ObservationIgnored
    private var mainWindowController: MainWindowController?
    @ObservationIgnored
    private var telemetryTask: Task<Void, Never>?
    @ObservationIgnored
    private var processPollingTask: Task<Void, Never>?
    @ObservationIgnored
    private var immediateProcessPollTask: Task<Void, Never>?
    @ObservationIgnored
    private var screenObserver: (any NSObjectProtocol)?
    @ObservationIgnored
    private var localEscapeMonitor: Any?
    @ObservationIgnored
    private var globalEscapeMonitor: Any?

    init(
        telemetryEngine: TelemetryEngine = TelemetryEngine(),
        processProvider: LiveProcessProvider = LiveProcessProvider(),
        deckStore: DeckStore? = nil,
        supervisorManager: SupervisorManager = SupervisorManager(),
        onQuit: (@MainActor () -> Void)? = nil
    ) {
        let resolvedStore = deckStore ?? DeckStore(defaultDisplayID: Self.primaryDisplayID())
        self.telemetryEngine = telemetryEngine
        self.processProvider = processProvider
        self.deckStore = resolvedStore
        self.supervisorManager = supervisorManager
        self.onQuit = onQuit
        self.deck = resolvedStore.deck
        self.snapshot = Self.placeholderSnapshot()
        self.loadAverage = LoadAverage.readCurrent()
        self.supervisorStatus = supervisorManager.status()
    }

    // MARK: - Lifecycle

    func start() {
        registerScreenObserver()
        supervisorStatus = supervisorManager.status()
        loadAverage = LoadAverage.readCurrent()
        syncAllPanels()
        syncMainWindow()
        startTelemetryPolling()
        startProcessPolling()
    }

    func stop() {
        telemetryTask?.cancel()
        telemetryTask = nil
        processPollingTask?.cancel()
        processPollingTask = nil
        immediateProcessPollTask?.cancel()
        immediateProcessPollTask = nil
        removeEscapeKeyMonitors()
        arrangeModeBannerController?.close()
        arrangeModeBannerController = nil
        mainWindowController?.close()
        mainWindowController = nil
        activeDragPoints.removeAll()
        activeResizeSizes.removeAll()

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
        if let activePoint = activeDragPoints[metric] {
            return activePoint
        }
        return deck.cards[metric]?.point ?? deckStore.cardLayout(for: metric).point
    }

    func cardSize(for metric: MetricKind) -> CardSize {
        if let activeSize = activeResizeSizes[metric] {
            return activeSize
        }
        return (deck.cards[metric]?.size ?? deckStore.cardLayout(for: metric).size).clamped()
    }

    func isCardVisible(_ metric: MetricKind) -> Bool {
        deck.cards[metric]?.isVisible ?? deckStore.cardLayout(for: metric).isVisible
    }

    // MARK: - User Actions

    func setArrangeMode(_ active: Bool) {
        guard isArrangeMode != active else { return }
        isArrangeMode = active
        activeDragPoints.removeAll()
        activeResizeSizes.removeAll()

        if active {
            installEscapeKeyMonitors()
            syncAllPanels()
            showArrangeModeBanner()
        } else {
            removeEscapeKeyMonitors()
            arrangeModeBannerController?.hide()
            syncAllPanels()
        }

        notifyStateChanged()
    }

    func toggleArrangeMode() {
        setArrangeMode(!isArrangeMode)
    }

    func setFloatOnTop(_ enabled: Bool) {
        deckStore.setFloatOnTop(enabled)
        deck = deckStore.deck
        syncAllPanels()
        notifyStateChanged()
    }

    func setCardVisible(_ metric: MetricKind, isVisible: Bool) {
        deckStore.setCardVisible(metric, isVisible: isVisible)
        deck = deckStore.deck
        activeDragPoints.removeValue(forKey: metric)
        activeResizeSizes.removeValue(forKey: metric)
        syncPanel(for: metric)
        notifyStateChanged()
    }

    var hasAnyVisibleDesktopCard: Bool {
        MetricKind.allCases.contains { isCardVisible($0) }
    }

    func toggleAllDesktopCards() {
        let shouldShow = !hasAnyVisibleDesktopCard
        for metric in MetricKind.allCases {
            deckStore.setCardVisible(metric, isVisible: shouldShow)
        }
        deck = deckStore.deck
        activeDragPoints.removeAll()
        activeResizeSizes.removeAll()
        syncAllPanels()
        notifyStateChanged()
    }

    func setColorTheme(_ theme: CardColorTheme) {
        deckStore.setColorTheme(theme)
        deck = deckStore.deck
        syncAllCardContents()
        notifyStateChanged()
    }

    func setGaugeStyle(_ style: GlassPulseCore.GaugeStyle) {
        deckStore.setGaugeStyle(style)
        deck = deckStore.deck
        syncAllPanels()
        notifyStateChanged()
    }

    func setBackgroundOpacity(_ opacity: Double) {
        deckStore.setBackgroundOpacity(opacity)
        deck = deckStore.deck
        syncAllPanels()
        notifyStateChanged()
    }

    func setNumberScale(_ scale: Double) {
        deckStore.setNumberScale(scale)
        deck = deckStore.deck
        syncAllPanels()
        notifyStateChanged()
    }

    func setGaugeScale(_ scale: Double) {
        deckStore.setGaugeScale(scale)
        deck = deckStore.deck
        syncAllPanels()
        notifyStateChanged()
    }

    func setShowGraphs(_ show: Bool) {
        deckStore.setShowGraphs(show)
        deck = deckStore.deck
        syncAllCardContents()
        notifyStateChanged()
    }

    func setShowSecondaryStats(_ show: Bool) {
        deckStore.setShowSecondaryStats(show)
        deck = deckStore.deck
        syncAllCardContents()
        notifyStateChanged()
    }

    func setMonitorMode(_ mode: MonitorDisplayMode) {
        deckStore.setMonitorMode(mode)
        deck = deckStore.deck
        notifyStateChanged()
    }

    func toggleMonitorMode() {
        let nextMode: MonitorDisplayMode = deck.appearance.monitorMode == .side ? .full : .side
        setMonitorMode(nextMode)
    }

    func setWindowOpacity(_ opacity: Double) {
        deckStore.setWindowOpacity(opacity)
        deck = deckStore.deck
        mainWindowController?.applyWindowOpacity(deck.appearance.windowOpacity)
        notifyStateChanged()
    }

    func resizeCard(_ metric: MetricKind, to size: CardSize) {
        let layout = deck.cards[metric] ?? deckStore.cardLayout(for: metric)
        let bounds = resolvedBounds(for: layout.point.displayID)
        activeDragPoints.removeValue(forKey: metric)
        activeResizeSizes.removeValue(forKey: metric)
        deckStore.resizeCard(metric, to: size, bounds: bounds)
        deck = deckStore.deck
        syncPanel(for: metric)
        notifyStateChanged()
    }

    func resizeAllCards(to size: CardSize) {
        activeDragPoints.removeAll()
        activeResizeSizes.removeAll()
        deckStore.resizeAllCards(to: size) { [weak self] displayID in
            self?.resolvedBounds(for: displayID)
        }
        deck = deckStore.deck
        syncAllPanels()
        notifyStateChanged()
    }

    func openMainWindow(tab: MainWindowTab = .monitor, closePopover: Bool = true) {
        if closePopover {
            onRequestClosePopover?()
        }
        supervisorStatus = supervisorManager.status()
        loadAverage = LoadAverage.readCurrent()
        let windowController = ensureMainWindowController()
        windowController.update(
            snapshot: makeSettingsSnapshot(),
            historyByMetric: makeHistoryByMetric(),
            loadAverage: loadAverage
        )
        windowController.updateProcesses(processes)
        windowController.applyWindowOpacity(deck.appearance.windowOpacity)
        windowController.open(tab: tab)
        pollProcessesImmediately()
    }

    func openSettingsWindow(closePopover: Bool = true) {
        openMainWindow(tab: .settings, closePopover: closePopover)
    }

    func setSupervisorEnabled(_ enabled: Bool) {
        supervisorError = nil
        do {
            if enabled {
                let rawPath = Bundle.main.executablePath ?? CommandLine.arguments.first ?? ""
                let trimmedPath = rawPath.trimmingCharacters(in: .whitespacesAndNewlines)
                let executablePath = trimmedPath.isEmpty
                    ? ""
                    : URL(fileURLWithPath: trimmedPath).standardizedFileURL.path
                try supervisorManager.enable(executablePath: executablePath)
            } else {
                try supervisorManager.disable()
            }
        } catch {
            supervisorError = error.localizedDescription
        }
        supervisorStatus = supervisorManager.status()
        notifyStateChanged()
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
        let currentSize = cardSize(for: metric)
        let bounds = resolvedBounds(for: currentPoint.displayID)
        let clamped = ScreenCoordinateConverter.clamp(currentPoint, cardSize: currentSize, in: bounds)
        let spot = deckStore.saveSpot(at: clamped)
        deck = deckStore.deck
        syncAllCardContents()
        notifyStateChanged()
        return spot
    }

    func deleteSpot(id: UUID) {
        deckStore.deleteSpot(id: id)
        deck = deckStore.deck
        syncAllCardContents()
        notifyStateChanged()
    }

    func snapCard(_ metric: MetricKind, toSpotID spotID: UUID) {
        if !isCardVisible(metric) {
            deckStore.setCardVisible(metric, isVisible: true)
            deck = deckStore.deck
        }

        let currentLayout = deck.cards[metric] ?? deckStore.cardLayout(for: metric)
        let currentSize = currentLayout.size.clamped()
        let currentBounds = resolvedBounds(for: currentLayout.point.displayID)
        let normalizedCurrent = ScreenCoordinateConverter.clamp(
            currentLayout.point,
            cardSize: currentSize,
            in: currentBounds
        )
        if normalizedCurrent != currentLayout.point {
            deckStore.moveCard(metric, to: normalizedCurrent, bounds: currentBounds, cardSize: currentSize)
            deck = deckStore.deck
        }

        let targetBounds = deck.spots
            .first(where: { $0.id == spotID })
            .map { resolvedBounds(for: $0.point.displayID) }

        _ = deckStore.snapCard(
            metric,
            toSpotID: spotID,
            targetBounds: targetBounds,
            sourceBounds: currentBounds,
            cardSize: currentSize
        )
        activeDragPoints.removeAll()
        activeResizeSizes.removeAll()
        deck = deckStore.deck
        syncAllPanels()
        notifyStateChanged()
    }

    func resetLayout() {
        deckStore.resetLayout(displayID: Self.primaryDisplayID())
        activeDragPoints.removeAll()
        activeResizeSizes.removeAll()
        deck = deckStore.deck
        syncAllPanels()
        notifyStateChanged()
    }

    private func quitApplication() {
        if let onQuit {
            onQuit()
        } else {
            NSApplication.shared.terminate(nil)
        }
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
        loadAverage = LoadAverage.readCurrent()
        hasReceivedLiveSample = true
        syncAllCardContents()
        notifyStateChanged()
    }

    // MARK: - Process Polling

    private func startProcessPolling() {
        processPollingTask?.cancel()
        processPollingTask = Task { @MainActor [weak self] in
            while !Task.isCancelled {
                if let self, self.mainWindowController?.isVisible == true {
                    let sampled = await self.processProvider.sampleAllAggregated()
                    guard !Task.isCancelled else { break }
                    self.applyProcesses(sampled)
                }

                do {
                    try await Task.sleep(for: .seconds(2))
                } catch {
                    break
                }
            }
        }
    }

    private func pollProcessesImmediately() {
        immediateProcessPollTask?.cancel()
        immediateProcessPollTask = Task { @MainActor [weak self] in
            guard let self else { return }
            let sampled = await self.processProvider.sampleAllAggregated()
            guard !Task.isCancelled else { return }
            self.applyProcesses(sampled)
        }
    }

    private func applyProcesses(_ newProcesses: [ProcessSummary]) {
        processes = newProcesses
        mainWindowController?.updateProcesses(newProcesses)
    }

    // MARK: - Main Window Synchronization

    private func ensureMainWindowController() -> MainWindowController {
        if let existing = mainWindowController {
            return existing
        }

        let actions = SettingsActions(
            onToggleArrangeMode: { [weak self] in
                self?.toggleArrangeMode()
            },
            onSetFloatOnTop: { [weak self] enabled in
                self?.setFloatOnTop(enabled)
            },
            onSetCardVisible: { [weak self] metric, isVisible in
                self?.setCardVisible(metric, isVisible: isVisible)
            },
            onSetColorTheme: { [weak self] theme in
                self?.setColorTheme(theme)
            },
            onSetGaugeStyle: { [weak self] style in
                self?.setGaugeStyle(style)
            },
            onSetBackgroundOpacity: { [weak self] opacity in
                self?.setBackgroundOpacity(opacity)
            },
            onSetNumberScale: { [weak self] scale in
                self?.setNumberScale(scale)
            },
            onSetGaugeScale: { [weak self] scale in
                self?.setGaugeScale(scale)
            },
            onSetShowGraphs: { [weak self] show in
                self?.setShowGraphs(show)
            },
            onSetShowSecondaryStats: { [weak self] show in
                self?.setShowSecondaryStats(show)
            },
            onSetMonitorMode: { [weak self] mode in
                self?.setMonitorMode(mode)
            },
            onSetWindowOpacity: { [weak self] opacity in
                self?.setWindowOpacity(opacity)
            },
            onResizeAllCards: { [weak self] size in
                self?.resizeAllCards(to: size)
            },
            onResizeCard: { [weak self] metric, size in
                self?.resizeCard(metric, to: size)
            },
            onSnapCardToSpot: { [weak self] metric, spotID in
                self?.snapCard(metric, toSpotID: spotID)
            },
            onDeleteSpot: { [weak self] spotID in
                self?.deleteSpot(id: spotID)
            },
            onSetSupervisorEnabled: { [weak self] enabled in
                self?.setSupervisorEnabled(enabled)
            },
            onResetLayout: { [weak self] in
                self?.resetLayout()
            },
            onQuit: { [weak self] in
                self?.quitApplication()
            }
        )

        let created = MainWindowController(
            initialSnapshot: makeSettingsSnapshot(),
            actions: actions,
            initialHistory: makeHistoryByMetric(),
            initialLoadAverage: loadAverage,
            initialProcesses: processes,
            onToggleAllDesktopCards: { [weak self] in
                self?.toggleAllDesktopCards()
            }
        )
        created.onVisibilityChanged = { [weak self] isVisible in
            guard isVisible else { return }
            self?.pollProcessesImmediately()
        }
        mainWindowController = created
        return created
    }

    private func makeHistoryByMetric() -> [MetricKind: [Double]] {
        var result: [MetricKind: [Double]] = [:]
        for metric in MetricKind.allCases {
            result[metric] = snapshot.history.values(for: metric)
        }
        return result
    }

    private func makeSettingsSnapshot() -> SettingsSnapshot {
        var displayDeck = deck
        if !activeDragPoints.isEmpty || !activeResizeSizes.isEmpty {
            for metric in MetricKind.allCases {
                guard var layout = displayDeck.cards[metric] else { continue }
                if let livePoint = activeDragPoints[metric] {
                    layout.point = livePoint
                }
                if let liveSize = activeResizeSizes[metric] {
                    layout.size = liveSize
                }
                displayDeck.cards[metric] = layout
            }
        }

        return SettingsSnapshot(
            deck: displayDeck,
            sample: snapshot.sample,
            historyByMetric: makeHistoryByMetric(),
            hasReceivedLiveSample: hasReceivedLiveSample,
            isArrangeMode: isArrangeMode,
            supervisorStatus: supervisorStatus,
            supervisorError: supervisorError
        )
    }

    private func syncMainWindow() {
        mainWindowController?.update(
            snapshot: makeSettingsSnapshot(),
            historyByMetric: makeHistoryByMetric(),
            loadAverage: loadAverage
        )
    }

    private func notifyStateChanged() {
        syncMainWindow()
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

        let isInteractivelyEditing = activeDragPoints[metric] != nil || activeResizeSizes[metric] != nil
        let displaySize = cardSize(for: metric)
        let bounds = resolvedBounds(for: layout.point.displayID)
        let normalizedPoint = ScreenCoordinateConverter.clamp(
            layout.point,
            cardSize: displaySize,
            in: bounds
        )
        if !isInteractivelyEditing, normalizedPoint != layout.point {
            deckStore.moveCard(metric, to: normalizedPoint, bounds: bounds, cardSize: displaySize)
            deck = deckStore.deck
            layout = deck.cards[metric] ?? layout
        }

        let origin = ScreenCoordinateConverter.appKitOrigin(
            for: layout.point,
            cardSize: displaySize,
            in: bounds
        )
        let appKitOrigin = NSPoint(x: origin.x, y: origin.y)
        let appKitSize = NSSize(width: displaySize.width, height: displaySize.height)

        let panelController = ensurePanelController(
            for: metric,
            initialOrigin: appKitOrigin,
            initialSize: appKitSize
        )
        let geometry = CardVisualGeometry.solve(for: displaySize, appearance: deck.appearance)
        panelController.applyPresentationMode(
            isArrangeMode: isArrangeMode,
            floatOnTop: deck.floatOnTop,
            shouldShowShadow: geometry.shouldShowShadow
        )

        if !isInteractivelyEditing {
            panelController.setFrameProgrammatically(origin: appKitOrigin, size: appKitSize)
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
        initialOrigin: NSPoint,
        initialSize: NSSize
    ) -> DesktopCardWindowController {
        if let existing = cardControllers[metric] {
            return existing
        }

        let controller = DesktopCardWindowController(
            metric: metric,
            initialOrigin: initialOrigin,
            initialSize: initialSize,
            rootView: makeCardView(for: metric)
        )
        controller.onFrameDragged = { [weak self] origin, reportedScreen in
            self?.handleCardDragged(metric: metric, origin: origin, reportedScreen: reportedScreen)
        }
        controller.onFrameDragEnded = { [weak self] origin, reportedScreen in
            self?.handleCardDragEnded(metric: metric, origin: origin, reportedScreen: reportedScreen)
        }
        controller.onFrameResized = { [weak self] frame, reportedScreen in
            self?.handleCardResized(metric: metric, frame: frame, reportedScreen: reportedScreen)
        }
        controller.onFrameResizeEnded = { [weak self] frame, reportedScreen in
            self?.handleCardResizeEnded(metric: metric, frame: frame, reportedScreen: reportedScreen)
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
            actions: actions,
            appearance: deck.appearance,
            cardSize: cardSize(for: metric)
        )
    }

    // MARK: - Interactive Drag & Resize Handling

    private func handleCardDragged(
        metric: MetricKind,
        origin: NSPoint,
        reportedScreen: NSScreen?
    ) {
        let size = cardSize(for: metric)
        let bounds = boundsForFrame(origin: origin, size: size, reportedScreen: reportedScreen)
        let clampedPoint = ScreenCoordinateConverter.screenPoint(
            fromAppKitOriginX: Double(origin.x),
            originY: Double(origin.y),
            cardSize: size,
            in: bounds
        )

        guard activeDragPoints[metric] != clampedPoint else { return }
        activeDragPoints[metric] = clampedPoint
        updateCardContent(for: metric)
        syncMainWindow()
    }

    private func handleCardDragEnded(
        metric: MetricKind,
        origin: NSPoint,
        reportedScreen: NSScreen?
    ) {
        let size = cardSize(for: metric)
        let bounds = boundsForFrame(origin: origin, size: size, reportedScreen: reportedScreen)
        let clampedPoint = ScreenCoordinateConverter.screenPoint(
            fromAppKitOriginX: Double(origin.x),
            originY: Double(origin.y),
            cardSize: size,
            in: bounds
        )

        activeDragPoints.removeValue(forKey: metric)
        deckStore.moveCard(metric, to: clampedPoint, bounds: bounds, cardSize: size)
        deck = deckStore.deck

        let clampedOrigin = ScreenCoordinateConverter.appKitOrigin(
            for: clampedPoint,
            cardSize: size,
            in: bounds
        )
        cardControllers[metric]?.setFrameProgrammatically(
            origin: NSPoint(x: clampedOrigin.x, y: clampedOrigin.y),
            size: NSSize(width: size.width, height: size.height)
        )
        updateCardContent(for: metric)
        notifyStateChanged()
    }

    private func handleCardResized(
        metric: MetricKind,
        frame: NSRect,
        reportedScreen: NSScreen?
    ) {
        let clampedSize = CardSize(width: Double(frame.width), height: Double(frame.height)).clamped()
        let bounds = boundsForFrame(origin: frame.origin, size: clampedSize, reportedScreen: reportedScreen)
        let clampedPoint = ScreenCoordinateConverter.screenPoint(
            fromAppKitOriginX: Double(frame.origin.x),
            originY: Double(frame.origin.y),
            cardSize: clampedSize,
            in: bounds
        )

        guard activeResizeSizes[metric] != clampedSize || activeDragPoints[metric] != clampedPoint else {
            return
        }
        activeResizeSizes[metric] = clampedSize
        activeDragPoints[metric] = clampedPoint
        updateCardContent(for: metric)
        syncMainWindow()
    }

    private func handleCardResizeEnded(
        metric: MetricKind,
        frame: NSRect,
        reportedScreen: NSScreen?
    ) {
        let clampedSize = CardSize(width: Double(frame.width), height: Double(frame.height)).clamped()
        let bounds = boundsForFrame(origin: frame.origin, size: clampedSize, reportedScreen: reportedScreen)
        let clampedPoint = ScreenCoordinateConverter.screenPoint(
            fromAppKitOriginX: Double(frame.origin.x),
            originY: Double(frame.origin.y),
            cardSize: clampedSize,
            in: bounds
        )

        activeResizeSizes.removeValue(forKey: metric)
        activeDragPoints.removeValue(forKey: metric)

        deckStore.resizeCard(metric, to: clampedSize, bounds: bounds)
        deckStore.moveCard(metric, to: clampedPoint, bounds: bounds, cardSize: clampedSize)
        deck = deckStore.deck

        let clampedOrigin = ScreenCoordinateConverter.appKitOrigin(
            for: clampedPoint,
            cardSize: clampedSize,
            in: bounds
        )
        cardControllers[metric]?.setFrameProgrammatically(
            origin: NSPoint(x: clampedOrigin.x, y: clampedOrigin.y),
            size: NSSize(width: clampedSize.width, height: clampedSize.height)
        )
        updateCardContent(for: metric)
        notifyStateChanged()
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
                self?.syncMainWindow()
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

    private func boundsForFrame(
        origin: NSPoint,
        size: CardSize,
        reportedScreen: NSScreen?
    ) -> DisplayBounds {
        let center = NSPoint(
            x: origin.x + CGFloat(size.width) * 0.5,
            y: origin.y + CGFloat(size.height) * 0.5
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
