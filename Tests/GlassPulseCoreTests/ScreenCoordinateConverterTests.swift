import Foundation
import Testing
@testable import GlassPulseCore

@Suite("ScreenCoordinateConverter")
struct ScreenCoordinateConverterTests {
    @Test("Clamps ScreenPoint within display visible frame and rounds to whole points")
    func clampsAndRoundsScreenPoint() {
        let bounds = DisplayBounds(
            displayID: "main",
            visibleMinX: 0,
            visibleMinY: 70,
            visibleWidth: 1440,
            visibleHeight: 805
        )
        #expect(CardSize.standard == CardSize(width: 248, height: 148))

        // Inside bounds with fractional values rounds to whole points
        let inside = ScreenCoordinateConverter.clamp(
            ScreenPoint(x: 24.4, y: 47.6, displayID: "main"),
            cardSize: .standard,
            in: bounds
        )
        #expect(inside == ScreenPoint(x: 24, y: 48, displayID: "main"))

        // Negative values clamp to (0, 0) without -0.0
        let negative = ScreenCoordinateConverter.clamp(
            ScreenPoint(x: -42.5, y: -0.2, displayID: "old-display"),
            cardSize: .standard,
            in: bounds
        )
        #expect(negative == ScreenPoint(x: 0, y: 0, displayID: "main"))
        #expect(negative.x.sign == .plus)
        #expect(negative.y.sign == .plus)

        // Values exceeding right/bottom edge clamp to (visibleWidth - cardWidth, visibleHeight - cardHeight)
        // maxX = 1440 - 248 = 1192, maxY = 805 - 148 = 657
        let overflow = ScreenCoordinateConverter.clamp(
            ScreenPoint(x: 2000, y: 950, displayID: "main"),
            cardSize: .standard,
            in: bounds
        )
        #expect(overflow == ScreenPoint(x: 1192, y: 657, displayID: "main"))

        // Display smaller than card clamps cleanly to (0, 0)
        let tinyDisplay = DisplayBounds(
            displayID: "tiny",
            visibleMinX: 0,
            visibleMinY: 0,
            visibleWidth: 200,
            visibleHeight: 100
        )
        let clampedTiny = ScreenCoordinateConverter.clamp(
            ScreenPoint(x: 50, y: 50, displayID: "tiny"),
            cardSize: .standard,
            in: tinyDisplay
        )
        #expect(clampedTiny == ScreenPoint(x: 0, y: 0, displayID: "tiny"))
    }

    @Test("Converts bidirectionally between top-left ScreenPoint and AppKit bottom-left origin with menu bar and Dock insets")
    func bidirectionalPrimaryDisplayWithInsets() {
        // 1440x900 display with 25pt menu bar at top and 70pt bottom Dock -> visibleFrame (0, 70, 1440, 805)
        let primary = DisplayBounds(
            displayID: "main",
            visibleMinX: 0,
            visibleMinY: 70,
            visibleWidth: 1440,
            visibleHeight: 805
        )

        // Top-left (0, 0) sits right below menu bar: originY = 70 + 805 - 0 - 148 = 727
        let topLeftOrigin = ScreenCoordinateConverter.appKitOrigin(
            for: ScreenPoint(x: 0, y: 0, displayID: "main"),
            cardSize: .standard,
            in: primary
        )
        #expect(topLeftOrigin.x == 0)
        #expect(topLeftOrigin.y == 727)

        // Offset (24, 48): originX = 24, originY = 70 + 805 - 48 - 148 = 679
        let offsetOrigin = ScreenCoordinateConverter.appKitOrigin(
            for: ScreenPoint(x: 24, y: 48, displayID: "main"),
            cardSize: .standard,
            in: primary
        )
        #expect(offsetOrigin.x == 24)
        #expect(offsetOrigin.y == 679)

        // Exact inverse recovers (24, 48)
        let roundTripped = ScreenCoordinateConverter.screenPoint(
            fromAppKitOriginX: offsetOrigin.x,
            originY: offsetOrigin.y,
            cardSize: .standard,
            in: primary
        )
        #expect(roundTripped == ScreenPoint(x: 24, y: 48, displayID: "main"))

        // Bottom-right corner (1192, 657) sits right above Dock: originY = 70
        let bottomRightOrigin = ScreenCoordinateConverter.appKitOrigin(
            for: ScreenPoint(x: 1192, y: 657, displayID: "main"),
            cardSize: .standard,
            in: primary
        )
        #expect(bottomRightOrigin.x == 1192)
        #expect(bottomRightOrigin.y == 70)
    }

    @Test("Converts bidirectionally on secondary multi-monitor displays and clamps out-of-bounds AppKit origins")
    func secondaryMonitorAndOutOfBoundsConversion() {
        // External monitor positioned to the left of primary with a 64pt left Dock and raised vertical alignment
        let secondary = DisplayBounds(
            displayID: "display-2",
            visibleMinX: -1856,
            visibleMinY: 120,
            visibleWidth: 1856,
            visibleHeight: 1055
        )

        // (32, 64) -> originX = -1856 + 32 = -1824, originY = 120 + 1055 - 64 - 148 = 963
        let origin = ScreenCoordinateConverter.appKitOrigin(
            for: ScreenPoint(x: 32, y: 64, displayID: "display-2"),
            cardSize: .standard,
            in: secondary
        )
        #expect(origin.x == -1824)
        #expect(origin.y == 963)

        let back = ScreenCoordinateConverter.screenPoint(
            fromAppKitOriginX: origin.x,
            originY: origin.y,
            cardSize: .standard,
            in: secondary
        )
        #expect(back == ScreenPoint(x: 32, y: 64, displayID: "display-2"))

        // Dragging above menu bar or off left edge clamps cleanly to (0, 0)
        let aboveTopLeft = ScreenCoordinateConverter.screenPoint(
            fromAppKitOriginX: -2200,
            originY: 1400,
            cardSize: .standard,
            in: secondary
        )
        #expect(aboveTopLeft == ScreenPoint(x: 0, y: 0, displayID: "display-2"))

        // Dragging below Dock or off right edge clamps to (1856 - 248, 1055 - 148) = (1608, 907)
        let belowBottomRight = ScreenCoordinateConverter.screenPoint(
            fromAppKitOriginX: 100,
            originY: -50,
            cardSize: .standard,
            in: secondary
        )
        #expect(belowBottomRight == ScreenPoint(x: 1608, y: 907, displayID: "display-2"))
    }

    @Test("Formats ScreenPoint as a clean integer (x, y) string for pills and clipboard copy")
    func formatsCoordinates() {
        #expect(
            ScreenCoordinateConverter.formatCoordinates(
                ScreenPoint(x: 24, y: 48, displayID: "main")
            ) == "(24, 48)"
        )
        #expect(
            ScreenCoordinateConverter.formatCoordinates(
                ScreenPoint(x: 24.4, y: 47.6, displayID: "main")
            ) == "(24, 48)"
        )
        #expect(
            ScreenCoordinateConverter.formatCoordinates(
                ScreenPoint(x: -0.2, y: 0, displayID: "main")
            ) == "(0, 0)"
        )
    }

    @Test("CardSize defines presets, clamps within minimum...maximum with non-finite fallback, and formats dimensions")
    func cardSizePresetsClampingAndFormatting() {
        #expect(CardSize.minimum == CardSize(width: 156, height: 84))
        #expect(CardSize.compact == CardSize(width: 184, height: 104))
        #expect(CardSize.standard == CardSize(width: 248, height: 148))
        #expect(CardSize.large == CardSize(width: 320, height: 192))
        #expect(CardSize.maximum == CardSize(width: 420, height: 280))

        // Below minimum and above maximum clamp cleanly
        #expect(CardSize(width: 40, height: 10).clamped() == .minimum)
        #expect(CardSize(width: 900, height: 500).clamped() == .maximum)

        // Fractional values inside range round to whole points
        #expect(CardSize(width: 247.6, height: 148.4).clamped() == CardSize(width: 248, height: 148))

        // Non-finite values fall back to .standard per axis
        #expect(CardSize(width: .nan, height: .infinity).clamped() == .standard)
        #expect(CardSize(width: -.infinity, height: 200).clamped() == CardSize(width: 248, height: 200))

        // Formatted dimensions
        #expect(CardSize.standard.formattedDimensions == "248×148")
        #expect(CardSize(width: 184.4, height: 103.6).formattedDimensions == "184×104")
        #expect(CardSize(width: .nan, height: .infinity).formattedDimensions == "248×148")
    }

    @Test("resizedAppKitRect preserves top-left anchor, clamps min/max size, and clamps inside right/bottom and compact display edges")
    func resizedAppKitRectAnchoringAndClamping() {
        let primary = DisplayBounds(
            displayID: "main",
            visibleMinX: 0,
            visibleMinY: 70,
            visibleWidth: 1440,
            visibleHeight: 805
        )

        // Normal resize keeps top-left corner (100, 800) anchored
        let normal = ScreenCoordinateConverter.resizedAppKitRect(
            anchorMinX: 100,
            anchorTopY: 800,
            requestedWidth: 300,
            requestedHeight: 200,
            in: primary
        )
        #expect(normal == AppKitRect(originX: 100, originY: 600, width: 300, height: 200))
        #expect(normal.originY + normal.height == 800)

        // Below minimum clamps to CardSize.minimum while keeping top-left anchored
        let belowMin = ScreenCoordinateConverter.resizedAppKitRect(
            anchorMinX: 100,
            anchorTopY: 800,
            requestedWidth: 40,
            requestedHeight: 20,
            in: primary
        )
        #expect(belowMin == AppKitRect(originX: 100, originY: 716, width: 156, height: 84))
        #expect(belowMin.originY + belowMin.height == 800)

        // Above maximum clamps to CardSize.maximum while keeping top-left anchored
        let aboveMax = ScreenCoordinateConverter.resizedAppKitRect(
            anchorMinX: 100,
            anchorTopY: 800,
            requestedWidth: 800,
            requestedHeight: 600,
            in: primary
        )
        #expect(aboveMax == AppKitRect(originX: 100, originY: 520, width: 420, height: 280))
        #expect(aboveMax.originY + aboveMax.height == 800)

        // Expanding near right and bottom edges slides origin inward so the Card stays inside visibleFrame
        let edgeClamped = ScreenCoordinateConverter.resizedAppKitRect(
            anchorMinX: 1200,
            anchorTopY: 220,
            requestedWidth: 320,
            requestedHeight: 192,
            in: primary
        )
        #expect(edgeClamped == AppKitRect(originX: 1120, originY: 70, width: 320, height: 192))
        #expect(edgeClamped.originX + edgeClamped.width == 1440)
        #expect(edgeClamped.originY == primary.visibleMinY)

        // Display smaller than CardSize.maximum caps size to display visibleWidth/visibleHeight
        let smallDisplay = DisplayBounds(
            displayID: "small",
            visibleMinX: -300,
            visibleMinY: 40,
            visibleWidth: 300,
            visibleHeight: 200
        )
        let cappedToDisplay = ScreenCoordinateConverter.resizedAppKitRect(
            anchorMinX: -280,
            anchorTopY: 220,
            requestedWidth: 420,
            requestedHeight: 280,
            in: smallDisplay
        )
        #expect(cappedToDisplay == AppKitRect(originX: -300, originY: 40, width: 300, height: 200))
    }
}
