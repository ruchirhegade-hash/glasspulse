import Foundation
import Testing
@testable import GlassPulseCore

@Suite("DeckStore")
struct DeckStoreTests {
    private static func makeTempStorageURL() -> (directory: URL, fileURL: URL) {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("GlassPulseTests-\(UUID().uuidString)", isDirectory: true)
        let fileURL = dir.appendingPathComponent("deck.json", isDirectory: false)
        return (dir, fileURL)
    }

    @Test("Default Deck places all four visible Cards in a non-overlapping grid and falls back cleanly on missing or corrupt files")
    func defaultDeckAndGracefulFallback() throws {
        let defaults = Deck.defaultDeck(displayID: "main")
        #expect(defaults.floatOnTop == false)
        #expect(defaults.spots.isEmpty)
        #expect(defaults.cards.count == MetricKind.allCases.count)

        let macBookAirBounds = DisplayBounds(
            displayID: "main",
            visibleMinX: 0,
            visibleMinY: 70,
            visibleWidth: 1440,
            visibleHeight: 805
        )
        var placedFrames: [(x: Double, y: Double)] = []
        for metric in MetricKind.allCases {
            let layout = try #require(defaults.cards[metric])
            #expect(layout.metric == metric)
            #expect(layout.isVisible == true)
            #expect(layout.point.displayID == "main")
            // Every default card fits inside a 13" MacBook Air visible frame without clamping
            let clamped = ScreenCoordinateConverter.clamp(
                layout.point,
                cardSize: .standard,
                in: macBookAirBounds
            )
            #expect(clamped == layout.point)

            for other in placedFrames {
                let overlapsX = abs(layout.point.x - other.x) < CardSize.standard.width
                let overlapsY = abs(layout.point.y - other.y) < CardSize.standard.height
                #expect(!(overlapsX && overlapsY))
            }
            placedFrames.append((layout.point.x, layout.point.y))
        }

        // Missing file falls back to default Deck
        let (missingDir, missingURL) = Self.makeTempStorageURL()
        defer { try? FileManager.default.removeItem(at: missingDir) }
        let freshStore = DeckStore(storageURL: missingURL)
        #expect(freshStore.deck == Deck.defaultDeck(displayID: "main"))

        // Corrupt JSON file falls back gracefully to default Deck
        try FileManager.default.createDirectory(at: missingDir, withIntermediateDirectories: true)
        try Data("{ not valid json".utf8).write(to: missingURL)
        let corruptStore = DeckStore(storageURL: missingURL)
        #expect(corruptStore.deck == Deck.defaultDeck(displayID: "main"))
    }

    @Test("Toggles Card visibility, toggles Float on Top, moves Cards with clamping, and persists across reloads")
    func visibilityFloatMoveAndPersistence() {
        let (dir, fileURL) = Self.makeTempStorageURL()
        defer { try? FileManager.default.removeItem(at: dir) }

        let store = DeckStore(storageURL: fileURL)
        let bounds = DisplayBounds(
            displayID: "main",
            visibleMinX: 0,
            visibleMinY: 70,
            visibleWidth: 1440,
            visibleHeight: 805
        )

        store.setCardVisible(.gpu, isVisible: false)
        store.setFloatOnTop(true)
        store.moveCard(
            .cpu,
            to: ScreenPoint(x: 2000, y: -30, displayID: "main"),
            bounds: bounds,
            cardSize: .standard
        )
        store.moveCard(
            .memory,
            to: ScreenPoint(x: 310, y: 120, displayID: "display-2"),
            bounds: nil
        )

        #expect(store.deck.cards[.gpu]?.isVisible == false)
        #expect(store.deck.cards[.cpu]?.isVisible == true)
        #expect(store.deck.floatOnTop == true)
        #expect(store.deck.cards[.cpu]?.point == ScreenPoint(x: 1192, y: 0, displayID: "main"))
        #expect(store.deck.cards[.memory]?.point == ScreenPoint(x: 310, y: 120, displayID: "display-2"))
        #expect(FileManager.default.fileExists(atPath: fileURL.path))

        // Reloading into a fresh DeckStore recovers exact persisted state
        let reloaded = DeckStore(storageURL: fileURL)
        #expect(reloaded.deck == store.deck)
        #expect(reloaded.deck.cards[.gpu]?.isVisible == false)
        #expect(reloaded.deck.floatOnTop == true)
        #expect(reloaded.deck.cards[.cpu]?.point == ScreenPoint(x: 1192, y: 0, displayID: "main"))
        #expect(reloaded.deck.cards[.memory]?.point == ScreenPoint(x: 310, y: 120, displayID: "display-2"))
    }

    @Test("Saves auto-numbered and custom Spots, reuses lowest unused number, and deletes without moving Cards")
    func saveAndDeleteSpots() {
        let (dir, fileURL) = Self.makeTempStorageURL()
        defer { try? FileManager.default.removeItem(at: dir) }

        let store = DeckStore(storageURL: fileURL)
        let originalCards = store.deck.cards

        let spot1 = store.saveSpot(at: ScreenPoint(x: 24, y: 48, displayID: "main"))
        let spot2 = store.saveSpot(name: "   ", at: ScreenPoint(x: 500, y: 60, displayID: "main"))
        let custom = store.saveSpot(name: "  Top Right  ", at: ScreenPoint(x: 1160, y: 24, displayID: "display-2"))

        #expect(spot1.name == "Spot 1")
        #expect(spot1.point == ScreenPoint(x: 24, y: 48, displayID: "main"))
        #expect(spot2.name == "Spot 2")
        #expect(custom.name == "Top Right")
        #expect(custom.point.displayID == "display-2")
        #expect(store.deck.spots == [spot1, spot2, custom])

        // Deleting Spot 1 does not move any Card and frees "Spot 1" for reuse
        store.deleteSpot(id: spot1.id)
        #expect(store.deck.spots == [spot2, custom])
        #expect(store.deck.cards == originalCards)

        let reused = store.saveSpot(name: "", at: ScreenPoint(x: 80, y: 90, displayID: "main"))
        #expect(reused.name == "Spot 1")

        let nextNumber = store.saveSpot(at: ScreenPoint(x: 100, y: 110, displayID: "main"))
        #expect(nextNumber.name == "Spot 3")

        // Persisted across reload
        let reloaded = DeckStore(storageURL: fileURL)
        #expect(reloaded.deck.spots == [spot2, custom, reused, nextNumber])
        #expect(reloaded.deck.cards == originalCards)
    }

    @Test("Snapping a Card to an unoccupied Spot moves it directly and returns nil")
    func snapCardToUnoccupiedSpot() {
        let (dir, fileURL) = Self.makeTempStorageURL()
        defer { try? FileManager.default.removeItem(at: dir) }

        let store = DeckStore(storageURL: fileURL)
        let openSpot = store.saveSpot(
            name: "Corner",
            at: ScreenPoint(x: 900, y: 40, displayID: "main")
        )

        let swapped = store.snapCard(.gpu, toSpotID: openSpot.id)
        #expect(swapped == nil)
        #expect(store.deck.cards[.gpu]?.point == openSpot.point)

        // Unknown Spot ID is a no-op returning nil
        #expect(store.snapCard(.cpu, toSpotID: UUID()) == nil)

        // Persisted across reload
        let reloaded = DeckStore(storageURL: fileURL)
        #expect(reloaded.deck.cards[.gpu]?.point == openSpot.point)
    }

    @Test("Snapping a Card to an occupied Spot swaps with a visible occupant within tolerance on the same display")
    func snapCardSwapsWithVisibleOccupant() {
        let (dir, fileURL) = Self.makeTempStorageURL()
        defer { try? FileManager.default.removeItem(at: dir) }

        let store = DeckStore(storageURL: fileURL)
        let cpuOrigin = ScreenPoint(x: 40, y: 40, displayID: "main")
        let memoryNearSpot = ScreenPoint(x: 710, y: 88, displayID: "main") // dx = +10, dy = -12 from (700, 100)
        store.moveCard(.cpu, to: cpuOrigin)
        store.moveCard(.memory, to: memoryNearSpot)

        let spot = store.saveSpot(
            name: "Focus",
            at: ScreenPoint(x: 700, y: 100, displayID: "main")
        )

        let swapped = store.snapCard(.cpu, toSpotID: spot.id, swapTolerance: 12)
        #expect(swapped == .memory)
        #expect(store.deck.cards[.cpu]?.point == spot.point)
        #expect(store.deck.cards[.memory]?.point == cpuOrigin)

        // Persisted across reload
        let reloaded = DeckStore(storageURL: fileURL)
        #expect(reloaded.deck.cards[.cpu]?.point == spot.point)
        #expect(reloaded.deck.cards[.memory]?.point == cpuOrigin)
    }

    @Test("Snapping ignores hidden Cards, Cards on other displays, and Cards outside tolerance")
    func snapCardSkipsNonOccupyingCards() {
        let (dir, fileURL) = Self.makeTempStorageURL()
        defer { try? FileManager.default.removeItem(at: dir) }

        let store = DeckStore(storageURL: fileURL)
        let spotPoint = ScreenPoint(x: 600, y: 200, displayID: "main")
        let spot = store.saveSpot(name: "Target", at: spotPoint)

        // Hidden card sitting directly on the spot -> should NOT swap
        store.moveCard(.memory, to: spotPoint)
        store.setCardVisible(.memory, isVisible: false)

        // Visible card at same (x, y) on a different display -> should NOT swap
        let otherDisplayPoint = ScreenPoint(x: 600, y: 200, displayID: "display-2")
        store.moveCard(.gpu, to: otherDisplayPoint)

        // Visible card on same display just outside default tolerance (13pt > 12pt) -> should NOT swap
        let outsideTolerancePoint = ScreenPoint(x: 613, y: 200, displayID: "main")
        store.moveCard(.power, to: outsideTolerancePoint)

        let cpuOrigin = ScreenPoint(x: 24, y: 24, displayID: "main")
        store.moveCard(.cpu, to: cpuOrigin)

        let swapped = store.snapCard(.cpu, toSpotID: spot.id, swapTolerance: 12)
        #expect(swapped == nil)
        #expect(store.deck.cards[.cpu]?.point == spotPoint)
        #expect(store.deck.cards[.memory]?.point == spotPoint)
        #expect(store.deck.cards[.gpu]?.point == otherDisplayPoint)
        #expect(store.deck.cards[.power]?.point == outsideTolerancePoint)
    }

    @Test("Snapping a Card to a Spot from a larger or disconnected display clamps to targetBounds and still swaps occupants")
    func snapCardClampsTargetSpotToResolvedBounds() {
        let (dir, fileURL) = Self.makeTempStorageURL()
        defer { try? FileManager.default.removeItem(at: dir) }

        let store = DeckStore(storageURL: fileURL)
        let laptopBounds = DisplayBounds(
            displayID: "main",
            visibleMinX: 0,
            visibleMinY: 70,
            visibleWidth: 1440,
            visibleHeight: 805
        )
        // Spot saved on a large disconnected 4K external monitor
        let externalSpot = store.saveSpot(
            name: "4K Corner",
            at: ScreenPoint(x: 3400, y: 1800, displayID: "disconnected-4k")
        )
        let expectedClamped = ScreenPoint(x: 1192, y: 657, displayID: "main")

        let cpuOrigin = ScreenPoint(x: 24, y: 24, displayID: "main")
        store.moveCard(.cpu, to: cpuOrigin, bounds: laptopBounds)
        store.moveCard(.memory, to: expectedClamped, bounds: laptopBounds)

        let swapped = store.snapCard(
            .cpu,
            toSpotID: externalSpot.id,
            targetBounds: laptopBounds,
            cardSize: .standard
        )
        #expect(swapped == .memory)
        #expect(store.deck.cards[.cpu]?.point == expectedClamped)
        #expect(store.deck.cards[.memory]?.point == cpuOrigin)

        let reloaded = DeckStore(storageURL: fileURL)
        #expect(reloaded.deck.cards[.cpu]?.point == expectedClamped)
        #expect(reloaded.deck.cards[.memory]?.point == cpuOrigin)
    }

    @Test("Resetting layout restores default Card visibility and positions while preserving saved Spots")
    func resetLayoutPreservesSpots() {
        let (dir, fileURL) = Self.makeTempStorageURL()
        defer { try? FileManager.default.removeItem(at: dir) }

        let store = DeckStore(storageURL: fileURL)
        store.setCardVisible(.cpu, isVisible: false)
        store.setCardVisible(.power, isVisible: false)
        store.moveCard(.memory, to: ScreenPoint(x: 900, y: 500, displayID: "display-2"))
        store.setFloatOnTop(true)
        let savedSpot = store.saveSpot(
            name: "Desk Corner",
            at: ScreenPoint(x: 1000, y: 40, displayID: "main")
        )

        store.resetLayout(displayID: "main")

        #expect(store.deck.cards == Deck.defaultDeck(displayID: "main").cards)
        #expect(store.deck.spots == [savedSpot])
        #expect(store.deck.floatOnTop == true)

        // Persisted after resetLayout
        let reloadedAfterReset = DeckStore(storageURL: fileURL)
        #expect(reloadedAfterReset.deck.cards == Deck.defaultDeck(displayID: "main").cards)
        #expect(reloadedAfterReset.deck.spots == [savedSpot])
    }

    @Test("Persists Appearance updates (Color Theme, Show Graphs, Show Secondary Stats) and normalizes custom hex")
    func appearanceMutationsAndPersistence() {
        let (dir, fileURL) = Self.makeTempStorageURL()
        defer { try? FileManager.default.removeItem(at: dir) }

        let store = DeckStore(storageURL: fileURL)
        #expect(store.deck.appearance == .default)
        #expect(store.deck.appearance.colorTheme == .monochrome)

        store.setColorTheme(.custom(hex: "3b82f6"))
        store.setShowGraphs(false)
        store.setShowSecondaryStats(false)

        #expect(store.deck.appearance.colorTheme == .custom(hex: "#3B82F6"))
        #expect(store.deck.appearance.showGraphs == false)
        #expect(store.deck.appearance.showSecondaryStats == false)

        let reloaded = DeckStore(storageURL: fileURL)
        #expect(reloaded.deck.appearance == store.deck.appearance)

        // Invalid custom hex normalizes safely back to .monochrome
        store.setColorTheme(.custom(hex: "invalid"))
        #expect(store.deck.appearance.colorTheme == .monochrome)

        // Full Appearance replacement persists cleanly
        let customAppearance = AppearanceSettings(
            colorTheme: .cobalt,
            showGraphs: true,
            showSecondaryStats: false
        )
        store.setAppearance(customAppearance)
        #expect(DeckStore(storageURL: fileURL).deck.appearance == customAppearance)
    }

    @Test("Resizing a Card clamps dimensions and keeps ScreenPoint inside DisplayBounds")
    func resizeCardClampsSizeAndPosition() {
        let (dir, fileURL) = Self.makeTempStorageURL()
        defer { try? FileManager.default.removeItem(at: dir) }

        let store = DeckStore(storageURL: fileURL)
        let bounds = DisplayBounds(
            displayID: "main",
            visibleMinX: 0,
            visibleMinY: 70,
            visibleWidth: 1440,
            visibleHeight: 805
        )

        // Place CPU card at bottom-right edge for standard size (1192, 657)
        store.moveCard(.cpu, to: ScreenPoint(x: 1192, y: 657, displayID: "main"), bounds: bounds)
        #expect(store.deck.cards[.cpu]?.point == ScreenPoint(x: 1192, y: 657, displayID: "main"))

        // Enlarge beyond maximum -> clamps to 420x280 AND pulls point inward to (1020, 525)
        store.resizeCard(.cpu, to: CardSize(width: 600, height: 400), bounds: bounds)
        #expect(store.deck.cards[.cpu]?.size == .maximum)
        #expect(store.deck.cards[.cpu]?.point == ScreenPoint(x: 1020, y: 525, displayID: "main"))

        // Shrink below minimum -> clamps to 156x84
        store.resizeCard(.memory, to: CardSize(width: 50, height: 20))
        #expect(store.deck.cards[.memory]?.size == .minimum)

        let reloaded = DeckStore(storageURL: fileURL)
        #expect(reloaded.deck.cards[.cpu]?.size == .maximum)
        #expect(reloaded.deck.cards[.cpu]?.point == ScreenPoint(x: 1020, y: 525, displayID: "main"))
        #expect(reloaded.deck.cards[.memory]?.size == .minimum)
    }

    @Test("Resizing all Cards updates all four Cards, clamps per display, and resetLayout restores standard sizes while preserving Appearance and Spots")
    func resizeAllCardsAndResetLayout() {
        let (dir, fileURL) = Self.makeTempStorageURL()
        defer { try? FileManager.default.removeItem(at: dir) }

        let store = DeckStore(storageURL: fileURL)
        let mainBounds = DisplayBounds(
            displayID: "main",
            visibleMinX: 0,
            visibleMinY: 70,
            visibleWidth: 1440,
            visibleHeight: 805
        )
        let secondaryBounds = DisplayBounds(
            displayID: "display-2",
            visibleMinX: -1280,
            visibleMinY: 0,
            visibleWidth: 1280,
            visibleHeight: 720
        )

        store.moveCard(.cpu, to: ScreenPoint(x: 1192, y: 657, displayID: "main"), bounds: mainBounds)
        store.moveCard(.gpu, to: ScreenPoint(x: 1032, y: 572, displayID: "display-2"), bounds: secondaryBounds)

        let appearance = AppearanceSettings(colorTheme: .frost, showGraphs: false, showSecondaryStats: true)
        store.setAppearance(appearance)
        let spot = store.saveSpot(name: "Corner", at: ScreenPoint(x: 1000, y: 40, displayID: "main"))

        store.resizeAllCards(to: .large) { displayID in
            switch displayID {
            case "main":
                return mainBounds
            case "display-2":
                return secondaryBounds
            default:
                return nil
            }
        }

        for metric in MetricKind.allCases {
            #expect(store.deck.cards[metric]?.size == .large)
        }
        // Main display: 1440 - 320 = 1120, 805 - 192 = 613
        #expect(store.deck.cards[.cpu]?.point == ScreenPoint(x: 1120, y: 613, displayID: "main"))
        // Secondary display: 1280 - 320 = 960, 720 - 192 = 528
        #expect(store.deck.cards[.gpu]?.point == ScreenPoint(x: 960, y: 528, displayID: "display-2"))

        // Reload confirms atomic persistence
        #expect(DeckStore(storageURL: fileURL).deck == store.deck)

        // Resetting layout resets Card sizes back to .standard while preserving Spots and Appearance
        store.resetLayout(displayID: "main")
        for metric in MetricKind.allCases {
            #expect(store.deck.cards[metric]?.size == .standard)
        }
        #expect(store.deck.spots == [spot])
        #expect(store.deck.appearance == appearance)
    }

    @Test("Snapping Cards with custom sizes clamps with Card size and preserves individual sizes on swap")
    func snapCardPreservesCustomSizes() {
        let (dir, fileURL) = Self.makeTempStorageURL()
        defer { try? FileManager.default.removeItem(at: dir) }

        let store = DeckStore(storageURL: fileURL)
        let bounds = DisplayBounds(
            displayID: "main",
            visibleMinX: 0,
            visibleMinY: 70,
            visibleWidth: 1440,
            visibleHeight: 805
        )

        store.resizeCard(.cpu, to: .large)
        store.resizeCard(.memory, to: .compact)

        let cpuOrigin = ScreenPoint(x: 24, y: 24, displayID: "main")
        let spotPoint = ScreenPoint(x: 1120, y: 613, displayID: "main")
        store.moveCard(.cpu, to: cpuOrigin, bounds: bounds)
        store.moveCard(.memory, to: spotPoint, bounds: bounds)

        // Spot saved slightly past large-Card right edge clamps cleanly using CPU's .large size (1440 - 320 = 1120)
        let spot = store.saveSpot(name: "Edge", at: ScreenPoint(x: 1300, y: 700, displayID: "main"))
        let displaced = store.snapCard(.cpu, toSpotID: spot.id, targetBounds: bounds)

        #expect(displaced == .memory)
        #expect(store.deck.cards[.cpu]?.point == spotPoint)
        #expect(store.deck.cards[.cpu]?.size == .large)
        #expect(store.deck.cards[.memory]?.point == cpuOrigin)
        #expect(store.deck.cards[.memory]?.size == .compact)
    }

    @Test("Snapping mixed-size Cards at screen edges detects occupants by raw/clamped spot and clamps displaced Large Card on swap")
    func snapCardMixedSizeEdgeOccupantDetectionAndClamping() {
        let (dir, fileURL) = Self.makeTempStorageURL()
        defer { try? FileManager.default.removeItem(at: dir) }

        let store = DeckStore(storageURL: fileURL)
        let bounds = DisplayBounds(
            displayID: "main",
            visibleMinX: 0,
            visibleMinY: 70,
            visibleWidth: 1440,
            visibleHeight: 805
        )

        // Compact Card (184x104) parked at bottom-right edge (1256, 701); Large Card (320x192) at top-left.
        store.resizeCard(.memory, to: .compact, bounds: bounds)
        store.resizeCard(.cpu, to: .large, bounds: bounds)

        let compactBottomRight = ScreenPoint(x: 1256, y: 701, displayID: "main")
        let cpuTopLeft = ScreenPoint(x: 24, y: 24, displayID: "main")
        store.moveCard(.memory, to: compactBottomRight, bounds: bounds)
        store.moveCard(.cpu, to: cpuTopLeft, bounds: bounds)

        // Spot saved at Compact Card's bottom-right edge (1256, 701)
        let cornerSpot = store.saveSpot(name: "Bottom Right", at: compactBottomRight)

        // 1. Snapping Large CPU to Compact's edge Spot detects Compact Memory (via raw spot) and swaps cleanly!
        let firstDisplaced = store.snapCard(.cpu, toSpotID: cornerSpot.id, targetBounds: bounds)
        #expect(firstDisplaced == .memory)
        #expect(store.deck.cards[.cpu]?.point == ScreenPoint(x: 1120, y: 613, displayID: "main"))
        #expect(store.deck.cards[.memory]?.point == cpuTopLeft)

        // 2. Move Compact Memory to top-right edge (1256, 24) where a Large Card would overflow right edge.
        let compactTopRight = ScreenPoint(x: 1256, y: 24, displayID: "main")
        store.moveCard(.memory, to: compactTopRight, bounds: bounds)

        // Snapping Compact Memory back to cornerSpot detects Large CPU sitting at (1120, 613)
        // (via spot clamped to CPU's Large size), AND clamps Large CPU's swapped point from (1256, 24) to (1120, 24)!
        let secondDisplaced = store.snapCard(.memory, toSpotID: cornerSpot.id, targetBounds: bounds)
        #expect(secondDisplaced == .cpu)
        #expect(store.deck.cards[.memory]?.point == compactBottomRight)
        #expect(store.deck.cards[.cpu]?.point == ScreenPoint(x: 1120, y: 24, displayID: "main"))

        // 3. Cross-display swap with explicit sourceBounds clamps displaced Large Card onto the source display!
        let secondaryBounds = DisplayBounds(
            displayID: "display-2",
            visibleMinX: -1280,
            visibleMinY: 0,
            visibleWidth: 1280,
            visibleHeight: 720
        )
        store.resizeCard(.gpu, to: .compact, bounds: secondaryBounds)
        store.resizeCard(.power, to: .large, bounds: bounds)
        // Compact GPU at bottom-right edge of secondary display (1280 - 184 = 1096, 720 - 104 = 616)
        store.moveCard(.gpu, to: ScreenPoint(x: 1096, y: 616, displayID: "display-2"), bounds: secondaryBounds)
        // Large Power occupying a Spot on main display
        let mainMidSpot = store.saveSpot(name: "Main Mid", at: ScreenPoint(x: 500, y: 300, displayID: "main"))
        store.moveCard(.power, to: mainMidSpot.point, bounds: bounds)

        let crossDisplaced = store.snapCard(
            .gpu,
            toSpotID: mainMidSpot.id,
            targetBounds: bounds,
            sourceBounds: secondaryBounds
        )
        #expect(crossDisplaced == .power)
        #expect(store.deck.cards[.gpu]?.point == mainMidSpot.point)
        // Displaced Large Power (320x192) clamped to secondary display: (1280 - 320 = 960, 720 - 192 = 528)
        #expect(store.deck.cards[.power]?.point == ScreenPoint(x: 960, y: 528, displayID: "display-2"))
    }

    @Test("DeckStore migrates an existing v1 deck.json file on disk without losing Spots or positions")
    func loadsLegacyV1DeckFileFromDisk() throws {
        let (dir, fileURL) = Self.makeTempStorageURL()
        defer { try? FileManager.default.removeItem(at: dir) }

        let spotID = UUID()
        let v1JSON = """
        {
          "cards" : [
            "cpu",
            {
              "isVisible" : true,
              "metric" : "cpu",
              "point" : { "displayID" : "main", "x" : 120, "y" : 80 }
            }
          ],
          "floatOnTop" : true,
          "spots" : [
            {
              "id" : "\(spotID.uuidString)",
              "name" : "Desk",
              "point" : { "displayID" : "main", "x" : 500, "y" : 40 }
            }
          ]
        }
        """
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        try Data(v1JSON.utf8).write(to: fileURL)

        let store = DeckStore(storageURL: fileURL)
        #expect(store.deck.floatOnTop == true)
        #expect(store.deck.appearance == .default)
        #expect(store.deck.spots.map(\.id) == [spotID])
        #expect(store.deck.cards[.cpu]?.point == ScreenPoint(x: 120, y: 80, displayID: "main"))
        #expect(store.deck.cards[.cpu]?.size == .standard)
        // Missing metrics in partial v1 file are backfilled with standard-sized defaults
        #expect(store.deck.cards.count == MetricKind.allCases.count)
        for metric in MetricKind.allCases {
            #expect(store.deck.cards[metric]?.size == .standard)
        }
    }

    @Test("DeckStore sets and clamps Gauge Style, Background Opacity, Number Scale, and Gauge Scale atomically")
    func appearanceV3SettersAndClamping() {
        let (dir, fileURL) = Self.makeTempStorageURL()
        defer { try? FileManager.default.removeItem(at: dir) }

        let store = DeckStore(storageURL: fileURL)

        store.setGaugeStyle(.arc)
        store.setBackgroundOpacity(0.45)
        store.setNumberScale(1.30)
        store.setGaugeScale(0.85)

        #expect(store.deck.appearance.gaugeStyle == .arc)
        #expect(store.deck.appearance.backgroundOpacity == 0.45)
        #expect(store.deck.appearance.numberScale == 1.30)
        #expect(store.deck.appearance.gaugeScale == 0.85)

        let reloaded = DeckStore(storageURL: fileURL)
        #expect(reloaded.deck.appearance == store.deck.appearance)

        // Clamping and non-finite guards through individual setters
        store.setBackgroundOpacity(-1.0)
        #expect(store.deck.appearance.backgroundOpacity == 0.0)
        store.setBackgroundOpacity(2.5)
        #expect(store.deck.appearance.backgroundOpacity == 1.0)
        store.setBackgroundOpacity(.nan)
        #expect(store.deck.appearance.backgroundOpacity == 1.0)

        store.setNumberScale(0.2)
        #expect(store.deck.appearance.numberScale == 0.65)
        store.setNumberScale(3.0)
        #expect(store.deck.appearance.numberScale == 1.60)
        store.setNumberScale(.infinity)
        #expect(store.deck.appearance.numberScale == 1.0)

        store.setGaugeScale(0.1)
        #expect(store.deck.appearance.gaugeScale == 0.65)
        store.setGaugeScale(5.0)
        #expect(store.deck.appearance.gaugeScale == 1.60)
        store.setGaugeScale(-.infinity)
        #expect(store.deck.appearance.gaugeScale == 1.0)

        // Mutated AppearanceSettings passed to setAppearance is also normalized and clamped
        var mutated = AppearanceSettings.default
        mutated.colorTheme = .custom(hex: "invalid-hex")
        mutated.gaugeStyle = .numberOnly
        mutated.backgroundOpacity = -2.0
        mutated.numberScale = 4.0
        mutated.gaugeScale = 0.2
        store.setAppearance(mutated)

        let reloadedNormalized = DeckStore(storageURL: fileURL)
        #expect(reloadedNormalized.deck.appearance.colorTheme == .monochrome)
        #expect(reloadedNormalized.deck.appearance.gaugeStyle == .numberOnly)
        #expect(reloadedNormalized.deck.appearance.backgroundOpacity == 0.0)
        #expect(reloadedNormalized.deck.appearance.numberScale == 1.60)
        #expect(reloadedNormalized.deck.appearance.gaugeScale == 0.65)
    }

    @Test("DeckStore migrates an existing v2 deck.json file seamlessly with v3 Appearance defaults")
    func loadsLegacyV2DeckFileFromDisk() throws {
        let (dir, fileURL) = Self.makeTempStorageURL()
        defer { try? FileManager.default.removeItem(at: dir) }

        let spotID = UUID()
        let v2JSON = """
        {
          "appearance" : {
            "colorTheme" : "sage",
            "showGraphs" : false,
            "showSecondaryStats" : true
          },
          "cards" : [
            "cpu",
            {
              "isVisible" : true,
              "metric" : "cpu",
              "point" : { "displayID" : "main", "x" : 80, "y" : 40 },
              "size" : { "height" : 192, "width" : 320 }
            }
          ],
          "floatOnTop" : false,
          "spots" : [
            {
              "id" : "\(spotID.uuidString)",
              "name" : "Corner",
              "point" : { "displayID" : "main", "x" : 1000, "y" : 24 }
            }
          ]
        }
        """
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        try Data(v2JSON.utf8).write(to: fileURL)

        let store = DeckStore(storageURL: fileURL)
        #expect(store.deck.appearance.colorTheme == .sage)
        #expect(store.deck.appearance.showGraphs == false)
        #expect(store.deck.appearance.showSecondaryStats == true)
        #expect(store.deck.appearance.gaugeStyle == .ring)
        #expect(store.deck.appearance.backgroundOpacity == 1.0)
        #expect(store.deck.appearance.numberScale == 1.0)
        #expect(store.deck.appearance.gaugeScale == 1.0)
        #expect(store.deck.cards[.cpu]?.size == .large)
        #expect(store.deck.spots.map(\.id) == [spotID])
    }

    @Test("DeckStore sets and persists MonitorDisplayMode and clamped App Window Opacity atomically")
    func monitorModeAndWindowOpacityPersistence() {
        let (dir, fileURL) = Self.makeTempStorageURL()
        defer { try? FileManager.default.removeItem(at: dir) }

        let store = DeckStore(storageURL: fileURL)
        #expect(store.deck.appearance.monitorMode == .full)
        #expect(store.deck.appearance.windowOpacity == 1.0)

        store.setMonitorMode(.side)
        store.setWindowOpacity(0.35)

        #expect(store.deck.appearance.monitorMode == .side)
        #expect(store.deck.appearance.windowOpacity == 0.35)

        let reloaded = DeckStore(storageURL: fileURL)
        #expect(reloaded.deck.appearance.monitorMode == .side)
        #expect(reloaded.deck.appearance.windowOpacity == 0.35)

        // Clamping & non-finite guards on setWindowOpacity
        store.setWindowOpacity(-0.5)
        #expect(store.deck.appearance.windowOpacity == 0.0)
        store.setWindowOpacity(3.0)
        #expect(store.deck.appearance.windowOpacity == 1.0)
        store.setWindowOpacity(.nan)
        #expect(store.deck.appearance.windowOpacity == 1.0)
        store.setWindowOpacity(.infinity)
        #expect(store.deck.appearance.windowOpacity == 1.0)

        // Switching back to full mode persists cleanly
        store.setMonitorMode(.full)
        store.setWindowOpacity(0.70)
        let reloadedAgain = DeckStore(storageURL: fileURL)
        #expect(reloadedAgain.deck.appearance.monitorMode == .full)
        #expect(reloadedAgain.deck.appearance.windowOpacity == 0.70)
    }

    @Test("DeckStore migrates an existing v3 deck.json file cleanly with v4 MonitorMode and WindowOpacity defaults")
    func loadsLegacyV3DeckFileFromDisk() throws {
        let (dir, fileURL) = Self.makeTempStorageURL()
        defer { try? FileManager.default.removeItem(at: dir) }

        let v3JSON = """
        {
          "appearance" : {
            "backgroundOpacity" : 0.4,
            "colorTheme" : "frost",
            "gaugeScale" : 0.9,
            "gaugeStyle" : "segmented",
            "numberScale" : 1.25,
            "showGraphs" : true,
            "showSecondaryStats" : false
          },
          "cards" : [
            "cpu",
            {
              "isVisible" : true,
              "metric" : "cpu",
              "point" : { "displayID" : "main", "x" : 40, "y" : 30 },
              "size" : { "height" : 148, "width" : 248 }
            }
          ],
          "floatOnTop" : true,
          "spots" : []
        }
        """
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        try Data(v3JSON.utf8).write(to: fileURL)

        let store = DeckStore(storageURL: fileURL)
        #expect(store.deck.appearance.colorTheme == .frost)
        #expect(store.deck.appearance.gaugeStyle == .segmented)
        #expect(store.deck.appearance.backgroundOpacity == 0.4)
        #expect(store.deck.appearance.numberScale == 1.25)
        #expect(store.deck.appearance.gaugeScale == 0.9)
        #expect(store.deck.appearance.monitorMode == .full)
        #expect(store.deck.appearance.windowOpacity == 1.0)
        #expect(store.deck.floatOnTop == true)
    }
}
