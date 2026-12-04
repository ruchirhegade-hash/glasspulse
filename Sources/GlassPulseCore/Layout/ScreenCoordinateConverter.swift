import Foundation

/// Represents a display's identifier and its AppKit visible frame (below the menu bar
/// and clear of the Dock) in global screen points.
public struct DisplayBounds: Codable, Hashable, Sendable {
    public var displayID: String
    public var visibleMinX: Double
    public var visibleMinY: Double
    public var visibleWidth: Double
    public var visibleHeight: Double

    public init(
        displayID: String,
        visibleMinX: Double,
        visibleMinY: Double,
        visibleWidth: Double,
        visibleHeight: Double
    ) {
        self.displayID = displayID
        self.visibleMinX = visibleMinX
        self.visibleMinY = visibleMinY
        self.visibleWidth = visibleWidth
        self.visibleHeight = visibleHeight
    }
}

/// Pure AppKit global-coordinate rectangle in screen points (bottom-left origin).
public struct AppKitRect: Equatable, Sendable {
    public var originX: Double
    public var originY: Double
    public var width: Double
    public var height: Double

    public init(originX: Double, originY: Double, width: Double, height: Double) {
        self.originX = originX
        self.originY = originY
        self.width = width
        self.height = height
    }
}

/// Dimensions of a desktop Card in points.
public struct CardSize: Codable, Hashable, Sendable {
    public var width: Double
    public var height: Double

    public static let minimum = CardSize(width: 156, height: 84)
    public static let compact = CardSize(width: 184, height: 104)
    public static let standard = CardSize(width: 248, height: 148)
    public static let large = CardSize(width: 320, height: 192)
    public static let maximum = CardSize(width: 420, height: 280)

    public init(width: Double, height: Double) {
        self.width = width
        self.height = height
    }

    /// Clamps width to `156...420` and height to `84...280`, falling back to `.standard`
    /// for non-finite values and rounding to whole points.
    public func clamped() -> CardSize {
        let clampedWidth = Self.clampDimension(
            width,
            min: Self.minimum.width,
            max: Self.maximum.width,
            fallback: Self.standard.width
        )
        let clampedHeight = Self.clampDimension(
            height,
            min: Self.minimum.height,
            max: Self.maximum.height,
            fallback: Self.standard.height
        )
        return CardSize(width: clampedWidth, height: clampedHeight)
    }

    /// Formats dimensions as whole points such as `"248×148"`.
    public var formattedDimensions: String {
        let w = width.isFinite ? Int(width.rounded()) : Int(Self.standard.width)
        let h = height.isFinite ? Int(height.rounded()) : Int(Self.standard.height)
        return "\(w)×\(h)"
    }

    private static func clampDimension(
        _ value: Double,
        min lowerBound: Double,
        max upperBound: Double,
        fallback: Double
    ) -> Double {
        guard value.isFinite else { return fallback }
        let clamped = Swift.min(upperBound, Swift.max(lowerBound, value))
        let rounded = clamped.rounded()
        return Swift.min(upperBound, Swift.max(lowerBound, rounded))
    }
}

/// Pure bidirectional converter between top-left visible-frame ScreenPoints and
/// AppKit bottom-left global window origins, with visible-frame clamping.
public enum ScreenCoordinateConverter {
    /// Clamps a ScreenPoint so a Card of `cardSize` stays completely within `bounds`,
    /// rounding to whole points for clean coordinate badges.
    public static func clamp(
        _ point: ScreenPoint,
        cardSize: CardSize = .standard,
        in bounds: DisplayBounds
    ) -> ScreenPoint {
        let maxX = max(0, bounds.visibleWidth - cardSize.width)
        let maxY = max(0, bounds.visibleHeight - cardSize.height)

        let x = clampAxis(point.x, max: maxX)
        let y = clampAxis(point.y, max: maxY)

        return ScreenPoint(x: x, y: y, displayID: bounds.displayID)
    }

    /// Converts a top-left visible-frame ScreenPoint to an AppKit bottom-left global window origin.
    public static func appKitOrigin(
        for screenPoint: ScreenPoint,
        cardSize: CardSize = .standard,
        in bounds: DisplayBounds
    ) -> (x: Double, y: Double) {
        let clamped = clamp(screenPoint, cardSize: cardSize, in: bounds)
        let originX = bounds.visibleMinX + clamped.x
        let originY = bounds.visibleMinY + bounds.visibleHeight - clamped.y - cardSize.height
        return (x: originX, y: originY)
    }

    /// Converts an AppKit bottom-left global window origin back to a clamped top-left
    /// visible-frame ScreenPoint.
    public static func screenPoint(
        fromAppKitOriginX originX: Double,
        originY: Double,
        cardSize: CardSize = .standard,
        in bounds: DisplayBounds
    ) -> ScreenPoint {
        let rawX = originX - bounds.visibleMinX
        let rawY = bounds.visibleMinY + bounds.visibleHeight - originY - cardSize.height
        return clamp(
            ScreenPoint(x: rawX, y: rawY, displayID: bounds.displayID),
            cardSize: cardSize,
            in: bounds
        )
    }

    /// Computes the clamped AppKit rectangle for an interactive bottom-right corner resize,
    /// keeping the Card's top-left corner (`anchorMinX`, `anchorTopY`) fixed whenever possible,
    /// clamping dimensions to `CardSize.minimum...maximum` (and to `bounds` if the display is
    /// smaller than `CardSize.maximum`), and keeping the full Card inside `bounds`.
    public static func resizedAppKitRect(
        anchorMinX: Double,
        anchorTopY: Double,
        requestedWidth: Double,
        requestedHeight: Double,
        in bounds: DisplayBounds
    ) -> AppKitRect {
        let clampedRequested = CardSize(width: requestedWidth, height: requestedHeight).clamped()
        let maxDisplayWidth = bounds.visibleWidth.isFinite
            ? max(CardSize.minimum.width, floor(bounds.visibleWidth))
            : CardSize.maximum.width
        let maxDisplayHeight = bounds.visibleHeight.isFinite
            ? max(CardSize.minimum.height, floor(bounds.visibleHeight))
            : CardSize.maximum.height
        let resolvedSize = CardSize(
            width: min(clampedRequested.width, maxDisplayWidth),
            height: min(clampedRequested.height, maxDisplayHeight)
        ).clamped()

        let width = resolvedSize.width
        let height = resolvedSize.height
        let visibleMaxX = bounds.visibleMinX + bounds.visibleWidth
        let visibleMaxY = bounds.visibleMinY + bounds.visibleHeight
        let safeAnchorMinX = anchorMinX.isFinite ? anchorMinX : bounds.visibleMinX
        let safeAnchorTopY = anchorTopY.isFinite ? anchorTopY : visibleMaxY

        let maxOriginX = visibleMaxX - width
        let maxOriginY = visibleMaxY - height

        let clampedX = max(bounds.visibleMinX, min(safeAnchorMinX, maxOriginX))
        let clampedY = max(bounds.visibleMinY, min(safeAnchorTopY - height, maxOriginY))

        let roundedX = clampedX.rounded()
        let roundedY = clampedY.rounded()

        let finalX = max(bounds.visibleMinX, min(roundedX, max(bounds.visibleMinX, maxOriginX)))
        let finalY = max(bounds.visibleMinY, min(roundedY, max(bounds.visibleMinY, maxOriginY)))

        return AppKitRect(
            originX: finalX == 0 ? 0 : finalX,
            originY: finalY == 0 ? 0 : finalY,
            width: width,
            height: height
        )
    }

    /// Formats a ScreenPoint as a clean integer coordinate string such as `"(24, 48)"`.
    public static func formatCoordinates(_ point: ScreenPoint) -> String {
        let x = point.x.isFinite ? Int(point.x.rounded()) : 0
        let y = point.y.isFinite ? Int(point.y.rounded()) : 0
        return "(\(x), \(y))"
    }

    private static func clampAxis(_ value: Double, max upperBound: Double) -> Double {
        guard !value.isNaN else { return 0 }
        let clamped = min(upperBound, max(0, value))
        let rounded = clamped.rounded()
        let fitted = rounded > upperBound ? floor(upperBound) : rounded
        return fitted == 0 ? 0 : fitted
    }
}
