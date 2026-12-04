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

    @Test("Deck with Cards, ScreenPoints, Spots, and Float on Top round-trips through JSON")
    func deckJSONRoundTrip() throws {
        let spotPoint = ScreenPoint(x: 24, y: 48, displayID: "main-display")
        let spot = Spot(id: UUID(), name: "Spot 1", point: spotPoint)
        let deck = Deck(
            cards: [
                .cpu: CardLayout(metric: .cpu, isVisible: true, point: spotPoint),
                .memory: CardLayout(
                    metric: .memory,
                    isVisible: false,
                    point: ScreenPoint(x: 260, y: 48, displayID: "main-display")
                ),
            ],
            spots: [spot],
            floatOnTop: true
        )

        let data = try JSONEncoder().encode(deck)
        let decoded = try JSONDecoder().decode(Deck.self, from: data)

        #expect(decoded == deck)
    }
}
