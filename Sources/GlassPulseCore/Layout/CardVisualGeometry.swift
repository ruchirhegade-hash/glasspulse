import Foundation

/// Pure layout geometry metrics solved for a Card from its `CardSize` and `AppearanceSettings`.
/// Guarantees strictly positive, non-overflowing dimensions across every supported Card size,
/// Gauge Style, Background Opacity, Number Scale, and Gauge Scale combination.
public struct CardVisualGeometry: Equatable, Sendable {
    public let horizontalPadding: Double
    public let verticalPadding: Double
    public let sectionSpacing: Double
    public let innerGap: Double
    public let cornerRadius: Double

    public let headerHeight: Double
    public let headerFontSize: Double
    public let headerIconSize: Double

    public let sparklineHeight: Double
    public let availableCenterHeight: Double
    public let availableContentWidth: Double

    public let radialDiameter: Double
    public let radialLineWidth: Double
    public let barHeight: Double
    public let segmentedTickCount: Int
    public let segmentedHeight: Double

    public let primaryNumberFontSize: Double
    public let primaryDetailFontSize: Double
    public let secondaryDetailFontSize: Double

    public let backdropOpacity: Double
    public let shouldRenderBackdrop: Bool
    public let borderOpacityMultiplier: Double
    public let shouldShowShadow: Bool

    public init(
        horizontalPadding: Double,
        verticalPadding: Double,
        sectionSpacing: Double,
        innerGap: Double,
        cornerRadius: Double,
        headerHeight: Double,
        headerFontSize: Double,
        headerIconSize: Double,
        sparklineHeight: Double,
        availableCenterHeight: Double,
        availableContentWidth: Double,
        radialDiameter: Double,
        radialLineWidth: Double,
        barHeight: Double,
        segmentedTickCount: Int,
        segmentedHeight: Double,
        primaryNumberFontSize: Double,
        primaryDetailFontSize: Double,
        secondaryDetailFontSize: Double,
        backdropOpacity: Double,
        shouldRenderBackdrop: Bool,
        borderOpacityMultiplier: Double,
        shouldShowShadow: Bool
    ) {
        self.horizontalPadding = horizontalPadding
        self.verticalPadding = verticalPadding
        self.sectionSpacing = sectionSpacing
        self.innerGap = innerGap
        self.cornerRadius = cornerRadius
        self.headerHeight = headerHeight
        self.headerFontSize = headerFontSize
        self.headerIconSize = headerIconSize
        self.sparklineHeight = sparklineHeight
        self.availableCenterHeight = availableCenterHeight
        self.availableContentWidth = availableContentWidth
        self.radialDiameter = radialDiameter
        self.radialLineWidth = radialLineWidth
        self.barHeight = barHeight
        self.segmentedTickCount = segmentedTickCount
        self.segmentedHeight = segmentedHeight
        self.primaryNumberFontSize = primaryNumberFontSize
        self.primaryDetailFontSize = primaryDetailFontSize
        self.secondaryDetailFontSize = secondaryDetailFontSize
        self.backdropOpacity = backdropOpacity
        self.shouldRenderBackdrop = shouldRenderBackdrop
        self.borderOpacityMultiplier = borderOpacityMultiplier
        self.shouldShowShadow = shouldShowShadow
    }

    /// Solves clean, non-overlapping visual layout geometry for a Card of `size` with `appearance`.
    public static func solve(for size: CardSize, appearance: AppearanceSettings) -> CardVisualGeometry {
        let clampedSize = size.clamped()
        let backgroundOpacity = AppearanceSettings.clampOpacity(appearance.backgroundOpacity)
        let numberScale = AppearanceSettings.clampScale(appearance.numberScale)
        let gaugeScale = AppearanceSettings.clampScale(appearance.gaugeScale)

        let minW = CardSize.minimum.width
        let maxW = CardSize.maximum.width
        let minH = CardSize.minimum.height
        let maxH = CardSize.maximum.height

        let wRatio = clamp01((clampedSize.width - minW) / max(1.0, maxW - minW))
        let hRatio = clamp01((clampedSize.height - minH) / max(1.0, maxH - minH))
        let minRatio = min(wRatio, hRatio)
        let scale = 0.45 * wRatio + 0.55 * hRatio

        let horizontalPadding = lerp(8.0, 18.0, wRatio)
        let verticalPadding = lerp(6.0, 15.0, hRatio)
        let sectionSpacing = lerp(3.0, 10.0, hRatio)
        let innerGap = max(2.0, sectionSpacing * 0.6)
        let cornerRadius = lerp(13.0, 22.0, minRatio)

        let headerHeight = lerp(14.0, 24.0, hRatio)
        let headerFontSize = lerp(10.0, 15.0, scale)
        let headerIconSize = lerp(9.0, 13.5, scale)

        let primaryDetailFontSize = lerp(9.5, 14.5, scale)
        let secondaryDetailFontSize = lerp(8.5, 12.5, scale)

        let availableContentWidth = max(1.0, clampedSize.width - 2.0 * horizontalPadding)
        let innerHeight = max(1.0, clampedSize.height - 2.0 * verticalPadding)
        let bodyHeight = max(1.0, innerHeight - headerHeight - sectionSpacing)

        let sparklineHeight: Double
        let availableCenterHeight: Double
        if appearance.showGraphs {
            let preferredSparkline = lerp(16.0, 44.0, hRatio)
            let heightForCenterAndSparkline = max(2.0, bodyHeight - sectionSpacing)
            let maxSparkline = min(heightForCenterAndSparkline * 0.34, max(1.0, heightForCenterAndSparkline - 1.0))
            let resolvedSparkline = min(preferredSparkline, maxSparkline)
            sparklineHeight = max(1.0, resolvedSparkline)
            availableCenterHeight = max(1.0, heightForCenterAndSparkline - sparklineHeight)
        } else {
            sparklineHeight = 0.0
            availableCenterHeight = bodyHeight
        }

        // Radial Gauge (.ring and .arc)
        let radialWidthFactor = appearance.showSecondaryStats ? 0.44 : 0.78
        let maxRadialDiameter = max(1.0, min(availableCenterHeight, availableContentWidth * radialWidthFactor))
        let baseRadialFraction = lerp(0.76, 0.64, minRatio)
        let baseRadialDiameter = maxRadialDiameter * baseRadialFraction
        let minRadialDiameter = min(maxRadialDiameter, 14.0)
        let radialDiameter = clamp(baseRadialDiameter * gaugeScale, min: minRadialDiameter, max: maxRadialDiameter)
        let radialLineWidth = clamp(radialDiameter * 0.095, min: 3.0, max: 9.0)

        // Linear Bar Gauge (.bar)
        let baseBarHeight = lerp(6.2, 10.0, scale)
        let maxBarHeight = min(16.0, availableCenterHeight * 0.35)
        let minBarHeight = min(4.0, maxBarHeight)
        let barHeight = max(1.0, clamp(baseBarHeight * gaugeScale, min: minBarHeight, max: maxBarHeight))

        // Segmented Tick Gauge (.segmented)
        let rawTickCount = Int((availableContentWidth / 20.0).rounded())
        let segmentedTickCount = min(16, max(8, rawTickCount))
        let baseSegmentedHeight = lerp(11.5, 17.5, scale)
        let maxSegmentedHeight = min(28.0, availableCenterHeight * 0.45)
        let minSegmentedHeight = min(10.0, maxSegmentedHeight)
        let segmentedHeight = max(1.0, clamp(baseSegmentedHeight * gaugeScale, min: minSegmentedHeight, max: maxSegmentedHeight))

        // Primary percentage readout typography
        let primaryNumberFontSize: Double
        switch appearance.gaugeStyle {
        case .ring, .arc:
            let radialFontCap = max(8.0, (radialDiameter - radialLineWidth * 2.0) * 0.44)
            let radialFontBase = baseRadialDiameter * 0.22
            let radialFontFloor = min(radialFontCap, 4.0)
            primaryNumberFontSize = clamp(radialFontBase * numberScale, min: radialFontFloor, max: radialFontCap)

        case .bar, .segmented:
            let gaugeHeight = appearance.gaugeStyle == .bar ? barHeight : segmentedHeight
            let remainingHeight = max(1.0, availableCenterHeight - gaugeHeight - innerGap)
            let verticalCap = max(1.0, remainingHeight * 0.78)
            let horizontalCap = max(1.0, availableContentWidth * (appearance.showSecondaryStats ? 0.16 : 0.28))
            let linearCap = min(verticalCap, horizontalCap)
            let linearBase = lerp(16.0, 28.0, scale)
            let linearFloor = min(linearCap, 6.0)
            primaryNumberFontSize = clamp(linearBase * numberScale, min: linearFloor, max: linearCap)

        case .numberOnly:
            let heightFactor = appearance.showSecondaryStats ? 0.56 : 0.82
            let widthFactor = appearance.showSecondaryStats ? 0.20 : 0.32
            let heroCap = max(1.0, min(availableCenterHeight * heightFactor, availableContentWidth * widthFactor))
            let heroBase = heroCap * 0.625
            let heroFloor = min(heroCap, 6.0)
            primaryNumberFontSize = clamp(heroBase * numberScale, min: heroFloor, max: heroCap)
        }

        // Background Opacity decoupling: zero ghost box & zero shadow at low opacity
        let backdropOpacity = backgroundOpacity <= AppearanceSettings.backdropHideThreshold ? 0.0 : backgroundOpacity
        let shouldRenderBackdrop = backdropOpacity > 0.0
        let borderOpacityMultiplier = backdropOpacity
        let shouldShowShadow = backgroundOpacity > 0.08

        return CardVisualGeometry(
            horizontalPadding: horizontalPadding,
            verticalPadding: verticalPadding,
            sectionSpacing: sectionSpacing,
            innerGap: innerGap,
            cornerRadius: cornerRadius,
            headerHeight: headerHeight,
            headerFontSize: headerFontSize,
            headerIconSize: headerIconSize,
            sparklineHeight: sparklineHeight,
            availableCenterHeight: availableCenterHeight,
            availableContentWidth: availableContentWidth,
            radialDiameter: radialDiameter,
            radialLineWidth: radialLineWidth,
            barHeight: barHeight,
            segmentedTickCount: segmentedTickCount,
            segmentedHeight: segmentedHeight,
            primaryNumberFontSize: primaryNumberFontSize,
            primaryDetailFontSize: primaryDetailFontSize,
            secondaryDetailFontSize: secondaryDetailFontSize,
            backdropOpacity: backdropOpacity,
            shouldRenderBackdrop: shouldRenderBackdrop,
            borderOpacityMultiplier: borderOpacityMultiplier,
            shouldShowShadow: shouldShowShadow
        )
    }

    private static func clamp01(_ value: Double) -> Double {
        min(1.0, max(0.0, value))
    }

    private static func clamp(_ value: Double, min lowerBound: Double, max upperBound: Double) -> Double {
        Swift.min(upperBound, Swift.max(lowerBound, value))
    }

    private static func lerp(_ start: Double, _ end: Double, _ t: Double) -> Double {
        start + (end - start) * t
    }
}
