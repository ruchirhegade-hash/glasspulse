import Foundation
import os

public extension Deck {
    /// Returns a tidy default 2x2 grid with all four Cards visible on the given display.
    static func defaultDeck(displayID: String = "main") -> Deck {
        let cards: [MetricKind: CardLayout] = [
            .cpu: CardLayout(
                metric: .cpu,
                isVisible: true,
                point: ScreenPoint(x: 24, y: 24, displayID: displayID)
            ),
            .memory: CardLayout(
                metric: .memory,
                isVisible: true,
                point: ScreenPoint(x: 288, y: 24, displayID: displayID)
            ),
            .gpu: CardLayout(
                metric: .gpu,
                isVisible: true,
                point: ScreenPoint(x: 24, y: 188, displayID: displayID)
            ),
            .power: CardLayout(
                metric: .power,
                isVisible: true,
                point: ScreenPoint(x: 288, y: 188, displayID: displayID)
            ),
        ]
        return Deck(cards: cards, spots: [], floatOnTop: false)
    }
}

/// Thread-safe, synchronous persistence and state store for the user's GlassPulse Deck.
public final class DeckStore: Sendable {
    public let storageURL: URL
    private let defaultDisplayID: String
    private let state: OSAllocatedUnfairLock<Deck>

    /// Default JSON location at `~/Library/Application Support/GlassPulse/deck.json`.
    public static var defaultStorageURL: URL {
        let appSupport = FileManager.default
            .urls(for: .applicationSupportDirectory, in: .userDomainMask)
            .first
            ?? FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Application Support", isDirectory: true)
        return appSupport
            .appendingPathComponent("GlassPulse", isDirectory: true)
            .appendingPathComponent("deck.json", isDirectory: false)
    }

    public var deck: Deck {
        state.withLock { $0 }
    }

    public init(
        storageURL: URL = DeckStore.defaultStorageURL,
        defaultDisplayID: String = "main"
    ) {
        self.storageURL = storageURL
        self.defaultDisplayID = defaultDisplayID
        let initial = Self.readDeck(from: storageURL, defaultDisplayID: defaultDisplayID)
        self.state = OSAllocatedUnfairLock(initialState: initial)
    }

    /// Reloads the Deck from disk, falling back cleanly to the default Deck when missing or corrupt.
    public func load() {
        let loaded = Self.readDeck(from: storageURL, defaultDisplayID: defaultDisplayID)
        state.withLock { $0 = loaded }
    }

    /// Atomically persists the current Deck to `storageURL`.
    public func save() throws {
        let snapshot = deck
        try Self.writeDeck(snapshot, to: storageURL)
    }

    /// Shows or hides a single Card and persists the updated Deck.
    public func setCardVisible(_ metric: MetricKind, isVisible: Bool) {
        mutateAndPersist { deck in
            var card = deck.cards[metric] ?? Self.defaultCard(for: metric, displayID: defaultDisplayID)
            card.isVisible = isVisible
            deck.cards[metric] = card
        }
    }

    /// Enables or disables Float on Top and persists the updated Deck.
    public func setFloatOnTop(_ enabled: Bool) {
        mutateAndPersist { deck in
            deck.floatOnTop = enabled
        }
    }

    /// Replaces the Deck's Appearance settings (normalizing Color Theme and clamping
    /// Background Opacity, Number Scale, and Gauge Scale) and persists atomically.
    public func setAppearance(_ appearance: AppearanceSettings) {
        let normalized = appearance.normalized()
        mutateAndPersist { deck in
            deck.appearance = normalized
        }
    }

    /// Updates the Deck's Color Theme (normalizing custom hex values) and persists.
    public func setColorTheme(_ theme: CardColorTheme) {
        let normalized = theme.normalized()
        mutateAndPersist { deck in
            deck.appearance.colorTheme = normalized
        }
    }

    /// Shows or hides sparkline graphs across Cards and persists the updated Deck.
    public func setShowGraphs(_ show: Bool) {
        mutateAndPersist { deck in
            deck.appearance.showGraphs = show
        }
    }

    /// Shows or hides secondary detail stats across Cards and persists the updated Deck.
    public func setShowSecondaryStats(_ show: Bool) {
        mutateAndPersist { deck in
            deck.appearance.showSecondaryStats = show
        }
    }

    /// Updates the Deck's Gauge Style and persists the updated Deck.
    public func setGaugeStyle(_ style: GaugeStyle) {
        mutateAndPersist { deck in
            deck.appearance.gaugeStyle = style
        }
    }

    /// Updates the Deck's Background Opacity (clamped to `0.0...1.0`) and persists atomically.
    public func setBackgroundOpacity(_ opacity: Double) {
        let clamped = AppearanceSettings.clampOpacity(opacity)
        mutateAndPersist { deck in
            deck.appearance.backgroundOpacity = clamped
        }
    }

    /// Updates the Deck's Number Scale (clamped to `0.65...1.60`) and persists atomically.
    public func setNumberScale(_ scale: Double) {
        let clamped = AppearanceSettings.clampScale(scale)
        mutateAndPersist { deck in
            deck.appearance.numberScale = clamped
        }
    }

    /// Updates the Deck's Gauge Scale (clamped to `0.65...1.60`) and persists atomically.
    public func setGaugeScale(_ scale: Double) {
        let clamped = AppearanceSettings.clampScale(scale)
        mutateAndPersist { deck in
            deck.appearance.gaugeScale = clamped
        }
    }

    /// Updates the Deck's Monitor display mode (`.full` or `.side`) and persists atomically.
    public func setMonitorMode(_ mode: MonitorDisplayMode) {
        mutateAndPersist { deck in
            deck.appearance.monitorMode = mode
        }
    }

    /// Updates the Deck's App Window Opacity (clamped to `0.0...1.0`) and persists atomically.
    public func setWindowOpacity(_ opacity: Double) {
        let clamped = AppearanceSettings.clampOpacity(opacity)
        mutateAndPersist { deck in
            deck.appearance.windowOpacity = clamped
        }
    }

    /// Resizes a single Card to `size.clamped()`, optionally clamping its ScreenPoint
    /// inside `bounds` so the resized Card never overflows the display's visible frame,
    /// and persists atomically.
    public func resizeCard(
        _ metric: MetricKind,
        to size: CardSize,
        bounds: DisplayBounds? = nil
    ) {
        let clampedSize = size.clamped()
        mutateAndPersist { deck in
            var card = deck.cards[metric] ?? Self.defaultCard(for: metric, displayID: defaultDisplayID)
            card.size = clampedSize
            if let bounds {
                card.point = ScreenCoordinateConverter.clamp(
                    card.point,
                    cardSize: clampedSize,
                    in: bounds
                )
            }
            deck.cards[metric] = card
        }
    }

    /// Resizes all four Cards to `size.clamped()`, clamping each Card's ScreenPoint when
    /// `boundsProvider` supplies bounds for its display, and persists once atomically.
    public func resizeAllCards(
        to size: CardSize,
        boundsProvider: ((String) -> DisplayBounds?)? = nil
    ) {
        let clampedSize = size.clamped()
        mutateAndPersist { deck in
            for metric in MetricKind.allCases {
                var card = deck.cards[metric] ?? Self.defaultCard(for: metric, displayID: defaultDisplayID)
                card.size = clampedSize
                if let bounds = boundsProvider?(card.point.displayID) {
                    card.point = ScreenCoordinateConverter.clamp(
                        card.point,
                        cardSize: clampedSize,
                        in: bounds
                    )
                }
                deck.cards[metric] = card
            }
        }
    }

    /// Moves a Card to a target ScreenPoint (clamping to `bounds` when provided) and persists.
    public func moveCard(
        _ metric: MetricKind,
        to point: ScreenPoint,
        bounds: DisplayBounds? = nil,
        cardSize: CardSize? = nil
    ) {
        mutateAndPersist { deck in
            var card = deck.cards[metric] ?? Self.defaultCard(for: metric, displayID: defaultDisplayID)
            let effectiveSize = cardSize ?? card.size
            let resolvedPoint = bounds.map {
                ScreenCoordinateConverter.clamp(point, cardSize: effectiveSize, in: $0)
            } ?? point
            card.point = resolvedPoint
            deck.cards[metric] = card
        }
    }

    /// Saves a reusable Spot at `point`, auto-naming with the lowest unused `"Spot N"`
    /// label when `name` is nil or blank, and persists the updated Deck.
    @discardableResult
    public func saveSpot(name: String? = nil, at point: ScreenPoint) -> Spot {
        let trimmedName = name?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return mutateAndPersist { deck in
            let resolvedName = trimmedName.isEmpty
                ? Self.nextAutoSpotName(existingSpots: deck.spots)
                : trimmedName
            let spot = Spot(name: resolvedName, point: point)
            deck.spots.append(spot)
            return spot
        }
    }

    /// Deletes a saved Spot without modifying any Card's ScreenPoint, and persists.
    public func deleteSpot(id: UUID) {
        mutateAndPersist { deck in
            deck.spots.removeAll { $0.id == id }
        }
    }

    /// Snaps `metric` to the saved Spot with `spotID`, clamping the target point to `targetBounds`
    /// when supplied (for example, if the Spot was saved on a larger or disconnected display).
    /// If another visible Card already occupies that Spot on the same display within `swapTolerance`
    /// points on both axes (matching the Spot's raw point, the moving Card's clamped target point,
    /// or the Spot clamped to the candidate Card's own size), the two Cards swap ScreenPoints —
    /// clamping the displaced Card's swapped ScreenPoint to `sourceBounds` (or `targetBounds` when
    /// on the same display) using the displaced Card's size — and the displaced Card's `MetricKind`
    /// is returned.
    @discardableResult
    public func snapCard(
        _ metric: MetricKind,
        toSpotID spotID: UUID,
        targetBounds: DisplayBounds? = nil,
        sourceBounds: DisplayBounds? = nil,
        cardSize: CardSize? = nil,
        swapTolerance: Double = 12
    ) -> MetricKind? {
        let tolerance = max(0, swapTolerance)
        return mutateAndPersist { deck in
            guard let spot = deck.spots.first(where: { $0.id == spotID }) else {
                return nil
            }

            var movingCard = deck.cards[metric] ?? Self.defaultCard(for: metric, displayID: defaultDisplayID)
            let effectiveSize = (cardSize ?? movingCard.size).clamped()
            let resolvedSpotPoint = targetBounds.map {
                ScreenCoordinateConverter.clamp(spot.point, cardSize: effectiveSize, in: $0)
            } ?? spot.point
            let previousPoint = movingCard.point

            var occupant: (metric: MetricKind, distanceSquared: Double)?
            for candidate in MetricKind.allCases where candidate != metric {
                guard let candidateCard = deck.cards[candidate],
                      candidateCard.isVisible,
                      candidateCard.point.displayID == resolvedSpotPoint.displayID
                else {
                    continue
                }

                var referencePoints = [resolvedSpotPoint]
                if spot.point.displayID == resolvedSpotPoint.displayID {
                    referencePoints.append(spot.point)
                }
                if let targetBounds {
                    let candidateClampedSpot = ScreenCoordinateConverter.clamp(
                        spot.point,
                        cardSize: candidateCard.size.clamped(),
                        in: targetBounds
                    )
                    referencePoints.append(candidateClampedSpot)
                }

                var bestCandidateDistSq: Double?
                for reference in referencePoints {
                    let dx = abs(candidateCard.point.x - reference.x)
                    let dy = abs(candidateCard.point.y - reference.y)
                    guard dx <= tolerance && dy <= tolerance else {
                        continue
                    }
                    let distSq = dx * dx + dy * dy
                    if bestCandidateDistSq == nil || distSq < bestCandidateDistSq! {
                        bestCandidateDistSq = distSq
                    }
                }

                guard let distSq = bestCandidateDistSq else {
                    continue
                }
                if occupant == nil || distSq < occupant!.distanceSquared {
                    occupant = (candidate, distSq)
                }
            }

            movingCard.point = resolvedSpotPoint
            deck.cards[metric] = movingCard

            if let displacedMetric = occupant?.metric, var displacedCard = deck.cards[displacedMetric] {
                let previousBounds: DisplayBounds? = sourceBounds
                    ?? (targetBounds?.displayID == previousPoint.displayID ? targetBounds : nil)
                let resolvedPreviousPoint = previousBounds.map {
                    ScreenCoordinateConverter.clamp(
                        previousPoint,
                        cardSize: displacedCard.size.clamped(),
                        in: $0
                    )
                } ?? previousPoint
                displacedCard.point = resolvedPreviousPoint
                deck.cards[displacedMetric] = displacedCard
            }

            return occupant?.metric
        }
    }

    /// Restores default Card visibility, ScreenPoints, and `.standard` sizes on `displayID`
    /// while preserving saved Spots, Appearance, and Float on Top, and persists the updated Deck.
    public func resetLayout(displayID: String = "main") {
        let defaultCards = Deck.defaultDeck(displayID: displayID).cards
        mutateAndPersist { deck in
            deck.cards = defaultCards
        }
    }

    /// Returns the current CardLayout for `metric`, falling back to its default layout.
    public func cardLayout(for metric: MetricKind) -> CardLayout {
        state.withLock { deck in
            deck.cards[metric] ?? Self.defaultCard(for: metric, displayID: defaultDisplayID)
        }
    }

    private func mutateAndPersist<T>(_ body: (inout Deck) -> T) -> T {
        state.withLockUnchecked { deck in
            let result = body(&deck)
            try? Self.writeDeck(deck, to: storageURL)
            return result
        }
    }

    private static func nextAutoSpotName(existingSpots: [Spot]) -> String {
        let usedNames = Set(existingSpots.map(\.name))
        var number = 1
        while usedNames.contains("Spot \(number)") {
            number += 1
        }
        return "Spot \(number)"
    }

    private static func defaultCard(for metric: MetricKind, displayID: String) -> CardLayout {
        Deck.defaultDeck(displayID: displayID).cards[metric]
            ?? CardLayout(metric: metric, isVisible: true, point: ScreenPoint(x: 24, y: 24, displayID: displayID))
    }

    private static func readDeck(from url: URL, defaultDisplayID: String) -> Deck {
        let fallback = Deck.defaultDeck(displayID: defaultDisplayID)
        guard let data = try? Data(contentsOf: url),
              var decoded = try? JSONDecoder().decode(Deck.self, from: data)
        else {
            return fallback
        }
        for metric in MetricKind.allCases where decoded.cards[metric] == nil {
            if let defaultCard = fallback.cards[metric] {
                decoded.cards[metric] = defaultCard
            }
        }
        return decoded
    }

    private static func writeDeck(_ deck: Deck, to url: URL) throws {
        let directory = url.deletingLastPathComponent()
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let data = try encoder.encode(deck)
        try data.write(to: url, options: [.atomic])
    }
}
