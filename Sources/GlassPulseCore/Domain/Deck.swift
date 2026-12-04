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

/// Persisted visibility and placement state for a single desktop Card.
public struct CardLayout: Codable, Hashable, Sendable {
    public var metric: MetricKind
    public var isVisible: Bool
    public var point: ScreenPoint

    public init(metric: MetricKind, isVisible: Bool, point: ScreenPoint) {
        self.metric = metric
        self.isVisible = isVisible
        self.point = point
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

/// The persisted user configuration recording visible Cards, their Screen Points,
/// saved Spots, and Float on Top preference.
public struct Deck: Codable, Hashable, Sendable {
    public var cards: [MetricKind: CardLayout]
    public var spots: [Spot]
    public var floatOnTop: Bool

    public init(
        cards: [MetricKind: CardLayout],
        spots: [Spot] = [],
        floatOnTop: Bool = false
    ) {
        self.cards = cards
        self.spots = spots
        self.floatOnTop = floatOnTop
    }
}
