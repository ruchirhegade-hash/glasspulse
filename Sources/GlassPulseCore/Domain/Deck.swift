import Foundation

/// A display-relative `(x, y)` coordinate measured in points from the top-left
/// corner of a display's visible frame (below the macOS menu bar and clear of the Dock).
public struct ScreenPoint: Codable, Hashable, Sendable {
    public var x: Double
    public var y: Double
    public var displayID: String

    public init(x: Double, y: Double, displayID: String) {
        self.x = x
        self.y = y
        self.displayID = displayID
    }
}

/// Persisted visibility, placement, and size state for a single desktop Card.
public struct CardLayout: Codable, Hashable, Sendable {
    public var metric: MetricKind
    public var isVisible: Bool
    public var point: ScreenPoint
    public var size: CardSize

    public init(
        metric: MetricKind,
        isVisible: Bool,
        point: ScreenPoint,
        size: CardSize = .standard
    ) {
        self.metric = metric
        self.isVisible = isVisible
        self.point = point
        self.size = size.clamped()
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.metric = try container.decode(MetricKind.self, forKey: .metric)
        self.isVisible = try container.decode(Bool.self, forKey: .isVisible)
        self.point = try container.decode(ScreenPoint.self, forKey: .point)
        let decodedSize = try container.decodeIfPresent(CardSize.self, forKey: .size) ?? .standard
        self.size = decodedSize.clamped()
    }

    private enum CodingKeys: String, CodingKey {
        case metric
        case isVisible
        case point
        case size
    }
}

/// A saved, named Screen Point that any Card can snap to in one click.
public struct Spot: Identifiable, Codable, Hashable, Sendable {
    public var id: UUID
    public var name: String
    public var point: ScreenPoint

    public init(id: UUID = UUID(), name: String, point: ScreenPoint) {
        self.id = id
        self.name = name
        self.point = point
    }
}

/// The persisted user configuration recording visible Cards, their Screen Points and sizes,
/// Appearance, saved Spots, and Float on Top preference.
public struct Deck: Codable, Hashable, Sendable {
    public var cards: [MetricKind: CardLayout]
    public var spots: [Spot]
    public var floatOnTop: Bool
    public var appearance: AppearanceSettings

    public init(
        cards: [MetricKind: CardLayout],
        spots: [Spot] = [],
        floatOnTop: Bool = false,
        appearance: AppearanceSettings = .default
    ) {
        self.cards = cards
        self.spots = spots
        self.floatOnTop = floatOnTop
        self.appearance = appearance
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.cards = try container.decode([MetricKind: CardLayout].self, forKey: .cards)
        self.spots = try container.decodeIfPresent([Spot].self, forKey: .spots) ?? []
        self.floatOnTop = try container.decodeIfPresent(Bool.self, forKey: .floatOnTop) ?? false
        self.appearance = try container.decodeIfPresent(AppearanceSettings.self, forKey: .appearance) ?? .default
    }

    private enum CodingKeys: String, CodingKey {
        case cards
        case spots
        case floatOnTop
        case appearance
    }
}
