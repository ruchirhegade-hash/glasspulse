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
}
