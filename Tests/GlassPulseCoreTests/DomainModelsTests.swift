import Foundation
import Testing
@testable import GlassPulseCore

@Suite("DomainModels")
struct DomainModelsTests {
    @Test("MetricKind exposes all four GLOSSARY titles and unique identifiers")
    func metricKindTitles() {
        #expect(MetricKind.allCases == [.cpu, .memory, .gpu, .power])
        #expect(MetricKind.cpu.title == "CPU")
        #expect(MetricKind.memory.title == "Memory")
        #expect(MetricKind.gpu.title == "GPU")
        #expect(MetricKind.power.title == "Power & Temps")
        #expect(Set(MetricKind.allCases.map(\.id)).count == 4)
    }

    @Test("Deck with Cards, sizes, Appearance, ScreenPoints, Spots, and Float on Top round-trips through JSON")
    func deckJSONRoundTrip() throws {
        let spotPoint = ScreenPoint(x: 24, y: 48, displayID: "main-display")
        let spot = Spot(id: UUID(), name: "Spot 1", point: spotPoint)
        let deck = Deck(
            cards: [
                .cpu: CardLayout(metric: .cpu, isVisible: true, point: spotPoint, size: .large),
                .memory: CardLayout(
                    metric: .memory,
                    isVisible: false,
                    point: ScreenPoint(x: 260, y: 48, displayID: "main-display"),
                    size: .compact
                ),
            ],
            spots: [spot],
            floatOnTop: true,
            appearance: AppearanceSettings(
                colorTheme: .sage,
                showGraphs: false,
                showSecondaryStats: true
            )
        )

        let data = try JSONEncoder().encode(deck)
        let decoded = try JSONDecoder().decode(Deck.self, from: data)

        #expect(decoded == deck)
    }

    @Test("Decodes legacy v1 Deck JSON missing appearance and per-Card size fields cleanly")
    func backwardCompatibleV1DeckDecoding() throws {
        let legacyV1JSON = """
        {
          "cards" : [
            "cpu",
            {
              "isVisible" : true,
              "metric" : "cpu",
              "point" : {
                "displayID" : "main",
                "x" : 24,
                "y" : 48
              }
            },
            "memory",
            {
              "isVisible" : false,
              "metric" : "memory",
              "point" : {
                "displayID" : "main",
                "x" : 300,
                "y" : 48
              }
            }
          ],
          "floatOnTop" : true,
          "spots" : []
        }
        """

        let decoded = try JSONDecoder().decode(Deck.self, from: Data(legacyV1JSON.utf8))
        #expect(decoded.floatOnTop == true)
        #expect(decoded.appearance == .default)
        #expect(decoded.appearance.colorTheme == .monochrome)
        #expect(decoded.appearance.showGraphs == true)
        #expect(decoded.appearance.showSecondaryStats == true)
        #expect(decoded.cards[.cpu]?.size == .standard)
        #expect(decoded.cards[.memory]?.size == .standard)
        #expect(decoded.cards[.memory]?.isVisible == false)

        // Out-of-range CardSize in JSON is clamped on decode
        let oversizedCardJSON = """
        {
          "isVisible" : true,
          "metric" : "gpu",
          "point" : { "displayID" : "main", "x" : 10, "y" : 20 },
          "size" : { "width" : 999, "height" : 20 }
        }
        """
        let decodedCard = try JSONDecoder().decode(CardLayout.self, from: Data(oversizedCardJSON.utf8))
        #expect(decodedCard.size == CardSize(width: CardSize.maximum.width, height: CardSize.minimum.height))
    }
}
