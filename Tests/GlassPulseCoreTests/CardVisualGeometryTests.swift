import Foundation
import Testing
@testable import GlassPulseCore

@Suite("CardVisualGeometry")
struct CardVisualGeometryTests {
    private static let presetSizes: [CardSize] = [
        .minimum,
        .compact,
        .standard,
        .large,
        .maximum,
    ]

    private static let testOpacities: [Double] = [0.0, 0.08, 0.5, 1.0]
    private static let testScales: [Double] = [0.65, 1.0, 1.6]
    private static let testBools: [Bool] = [true, false]

    @Test("Exhaustive matrix guarantees strictly positive, bounded, non-overflowing geometry for every configuration")
    func exhaustiveBoundsInvariants() {
        var evaluatedCount = 0

        for size in Self.presetSizes {
            let clampedSize = size.clamped()
            for gaugeStyle in GaugeStyle.allCases {
                for opacity in Self.testOpacities {
                    for numberScale in Self.testScales {
                        for gaugeScale in Self.testScales {
                            for showGraphs in Self.testBools {
                                for showSecondaryStats in Self.testBools {
                                    let appearance = AppearanceSettings(
                                        colorTheme: .monochrome,
                                        showGraphs: showGraphs,
                                        showSecondaryStats: showSecondaryStats,
                                        gaugeStyle: gaugeStyle,
                                        backgroundOpacity: opacity,
                                        numberScale: numberScale,
                                        gaugeScale: gaugeScale
                                    )
                                    let g = CardVisualGeometry.solve(for: size, appearance: appearance)
                                    evaluatedCount += 1

                                    // Strictly positive finite dimensions
                                    #expect(g.horizontalPadding.isFinite && g.horizontalPadding > 0)
                                    #expect(g.verticalPadding.isFinite && g.verticalPadding > 0)
                                    #expect(g.sectionSpacing.isFinite && g.sectionSpacing > 0)
                                    #expect(g.cornerRadius.isFinite && g.cornerRadius > 0)
                                    #expect(g.headerHeight.isFinite && g.headerHeight > 0)
                                    #expect(g.headerFontSize.isFinite && g.headerFontSize > 0)
                                    #expect(g.headerIconSize.isFinite && g.headerIconSize > 0)
                                    #expect(g.availableCenterHeight.isFinite && g.availableCenterHeight > 0)
                                    #expect(g.availableContentWidth.isFinite && g.availableContentWidth > 0)
                                    #expect(g.radialDiameter.isFinite && g.radialDiameter > 0)
                                    #expect(g.radialLineWidth.isFinite && g.radialLineWidth >= 3.0 && g.radialLineWidth <= 9.0)
                                    #expect(g.barHeight.isFinite && g.barHeight >= 4.0 && g.barHeight <= 16.0)
                                    #expect(g.segmentedTickCount >= 8 && g.segmentedTickCount <= 16)
                                    #expect(g.segmentedHeight.isFinite && g.segmentedHeight >= 10.0 && g.segmentedHeight <= 28.0)
                                    #expect(g.primaryNumberFontSize.isFinite && g.primaryNumberFontSize > 0)
                                    #expect(g.primaryDetailFontSize.isFinite && g.primaryDetailFontSize > 0)
                                    #expect(g.secondaryDetailFontSize.isFinite && g.secondaryDetailFontSize > 0)

                                    // Sparkline collapses to zero iff !showGraphs
                                    if showGraphs {
                                        #expect(g.sparklineHeight.isFinite && g.sparklineHeight > 0)
                                    } else {
                                        #expect(g.sparklineHeight == 0)
                                    }

                                    // Non-overflowing vertical and horizontal bounds
                                    #expect(
                                        g.headerHeight + g.sparklineHeight + g.availableCenterHeight
                                            <= clampedSize.height + 0.001
                                    )
                                    #expect(g.radialDiameter <= g.availableCenterHeight + 0.001)
                                    #expect(g.radialDiameter <= g.availableContentWidth + 0.001)
                                    let radialWidthCap = g.availableContentWidth * (showSecondaryStats ? 0.44 : 0.78)
                                    #expect(g.radialDiameter <= radialWidthCap + 0.001)
                                    #expect(g.barHeight <= g.availableCenterHeight * 0.35 + 0.001)
                                    #expect(g.segmentedHeight <= g.availableCenterHeight * 0.45 + 0.001)

                                    // Primary number typography bounds per Gauge Style
                                    switch gaugeStyle {
                                    case .ring, .arc:
                                        #expect(g.primaryNumberFontSize <= g.radialDiameter * 0.34 + 0.001)
                                    case .bar:
                                        #expect(g.primaryNumberFontSize + g.barHeight <= g.availableCenterHeight + 0.001)
                                    case .segmented:
                                        #expect(g.primaryNumberFontSize + g.segmentedHeight <= g.availableCenterHeight + 0.001)
                                    case .numberOnly:
                                        let heroCap = min(
                                            g.availableCenterHeight * (showSecondaryStats ? 0.56 : 0.82),
                                            g.availableContentWidth * 0.32
                                        )
                                        #expect(g.primaryNumberFontSize <= heroCap + 0.001)
                                    }

                                    // Opacity decoupling invariants
                                    #expect(g.borderOpacityMultiplier == g.backdropOpacity)
                                    if opacity <= 0.02 {
                                        #expect(g.backdropOpacity == 0.0)
                                    } else {
                                        #expect(g.backdropOpacity == opacity)
                                    }
                                    #expect(g.shouldShowWindowShadow == (opacity > 0.08))
                                    #expect(g.usesLowOpacityContrastScrim == (opacity < 0.30))
                                }
                            }
                        }
                    }
                }
            }
        }

        // 5 sizes × 5 styles × 4 opacities × 3 numberScales × 3 gaugeScales × 2 showGraphs × 2 showSecondaryStats
        #expect(evaluatedCount == 3600)
    }

    @Test("Number Scale and Gauge Scale respond monotonically on Standard and Large Cards across all Gauge Styles")
    func monotonicScalingResponse() {
        for size in [CardSize.standard, CardSize.large] {
            for showGraphs in Self.testBools {
                for showSecondaryStats in Self.testBools {
                    for gaugeStyle in GaugeStyle.allCases {
                        // Number Scale monotonicity (0.65 < 1.0 < 1.6)
                        let smallNum = CardVisualGeometry.solve(
                            for: size,
                            appearance: AppearanceSettings(
                                showGraphs: showGraphs,
                                showSecondaryStats: showSecondaryStats,
                                gaugeStyle: gaugeStyle,
                                numberScale: 0.65,
                                gaugeScale: 1.0
                            )
                        )
                        let defaultNum = CardVisualGeometry.solve(
                            for: size,
                            appearance: AppearanceSettings(
                                showGraphs: showGraphs,
                                showSecondaryStats: showSecondaryStats,
                                gaugeStyle: gaugeStyle,
                                numberScale: 1.0,
                                gaugeScale: 1.0
                            )
                        )
                        let largeNum = CardVisualGeometry.solve(
                            for: size,
                            appearance: AppearanceSettings(
                                showGraphs: showGraphs,
                                showSecondaryStats: showSecondaryStats,
                                gaugeStyle: gaugeStyle,
                                numberScale: 1.6,
                                gaugeScale: 1.0
                            )
                        )
                        #expect(smallNum.primaryNumberFontSize < defaultNum.primaryNumberFontSize)
                        #expect(defaultNum.primaryNumberFontSize < largeNum.primaryNumberFontSize)

                        // Gauge Scale monotonicity (0.65 < 1.0 < 1.6)
                        let smallGauge = CardVisualGeometry.solve(
                            for: size,
                            appearance: AppearanceSettings(
                                showGraphs: showGraphs,
                                showSecondaryStats: showSecondaryStats,
                                gaugeStyle: gaugeStyle,
                                numberScale: 1.0,
                                gaugeScale: 0.65
                            )
                        )
                        let defaultGauge = CardVisualGeometry.solve(
                            for: size,
                            appearance: AppearanceSettings(
                                showGraphs: showGraphs,
                                showSecondaryStats: showSecondaryStats,
                                gaugeStyle: gaugeStyle,
                                numberScale: 1.0,
                                gaugeScale: 1.0
                            )
                        )
                        let largeGauge = CardVisualGeometry.solve(
                            for: size,
                            appearance: AppearanceSettings(
                                showGraphs: showGraphs,
                                showSecondaryStats: showSecondaryStats,
                                gaugeStyle: gaugeStyle,
                                numberScale: 1.0,
                                gaugeScale: 1.6
                            )
                        )
                        #expect(smallGauge.radialDiameter < defaultGauge.radialDiameter)
                        #expect(defaultGauge.radialDiameter < largeGauge.radialDiameter)
                        #expect(smallGauge.barHeight < defaultGauge.barHeight)
                        #expect(defaultGauge.barHeight < largeGauge.barHeight)
                        #expect(smallGauge.segmentedHeight < defaultGauge.segmentedHeight)
                        #expect(defaultGauge.segmentedHeight < largeGauge.segmentedHeight)
                    }
                }
            }
        }
    }

    @Test("Background Opacity thresholds cleanly disable ghost backdrop, border, and shadow at low opacity")
    func opacityThresholds() {
        let zero = CardVisualGeometry.solve(
            for: .standard,
            appearance: AppearanceSettings(backgroundOpacity: 0.0)
        )
        #expect(zero.backdropOpacity == 0.0)
        #expect(zero.borderOpacityMultiplier == 0.0)
        #expect(zero.shouldShowWindowShadow == false)
        #expect(zero.usesLowOpacityContrastScrim == true)

        let twoPercent = CardVisualGeometry.solve(
            for: .standard,
            appearance: AppearanceSettings(backgroundOpacity: 0.02)
        )
        #expect(twoPercent.backdropOpacity == 0.0)
        #expect(twoPercent.borderOpacityMultiplier == 0.0)
        #expect(twoPercent.shouldShowWindowShadow == false)
        #expect(twoPercent.usesLowOpacityContrastScrim == true)

        let eightPercent = CardVisualGeometry.solve(
            for: .standard,
            appearance: AppearanceSettings(backgroundOpacity: 0.08)
        )
        #expect(eightPercent.backdropOpacity == 0.08)
        #expect(eightPercent.borderOpacityMultiplier == 0.08)
        #expect(eightPercent.shouldShowWindowShadow == false)
        #expect(eightPercent.usesLowOpacityContrastScrim == true)

        let ninePercent = CardVisualGeometry.solve(
            for: .standard,
            appearance: AppearanceSettings(backgroundOpacity: 0.09)
        )
        #expect(ninePercent.shouldShowWindowShadow == true)
        #expect(ninePercent.usesLowOpacityContrastScrim == true)

        let thirtyPercent = CardVisualGeometry.solve(
            for: .standard,
            appearance: AppearanceSettings(backgroundOpacity: 0.30)
        )
        #expect(thirtyPercent.shouldShowWindowShadow == true)
        #expect(thirtyPercent.usesLowOpacityContrastScrim == false)

        let half = CardVisualGeometry.solve(
            for: .standard,
            appearance: AppearanceSettings(backgroundOpacity: 0.5)
        )
        #expect(half.backdropOpacity == 0.5)
        #expect(half.borderOpacityMultiplier == 0.5)
        #expect(half.shouldShowWindowShadow == true)
        #expect(half.usesLowOpacityContrastScrim == false)

        let full = CardVisualGeometry.solve(
            for: .standard,
            appearance: AppearanceSettings(backgroundOpacity: 1.0)
        )
        #expect(full.backdropOpacity == 1.0)
        #expect(full.borderOpacityMultiplier == 1.0)
        #expect(full.shouldShowWindowShadow == true)
        #expect(full.usesLowOpacityContrastScrim == false)
    }

    @Test("Solver clamps extreme aspect ratios and mutated out-of-range or non-finite inputs safely")
    func extremeAndDegenerateInputs() {
        var mutatedAppearance = AppearanceSettings.default
        mutatedAppearance.backgroundOpacity = .nan
        mutatedAppearance.numberScale = -5.0
        mutatedAppearance.gaugeScale = .infinity

        let extremeSizes: [CardSize] = [
            CardSize(width: 420, height: 84),
            CardSize(width: 156, height: 280),
            CardSize(width: .nan, height: -.infinity),
            CardSize(width: 10, height: 10),
            CardSize(width: 2000, height: 2000),
        ]

        for size in extremeSizes {
            for style in GaugeStyle.allCases {
                mutatedAppearance.gaugeStyle = style
                let g = CardVisualGeometry.solve(for: size, appearance: mutatedAppearance)
                let clamped = size.clamped()

                #expect(g.availableContentWidth > 0)
                #expect(g.availableCenterHeight > 0)
                #expect(g.radialDiameter > 0 && g.radialDiameter <= g.availableCenterHeight + 0.001)
                #expect(g.primaryNumberFontSize > 0 && g.primaryNumberFontSize.isFinite)
                #expect(g.headerHeight + g.sparklineHeight + g.availableCenterHeight <= clamped.height + 0.001)
                // Non-finite opacity falls back to 1.0
                #expect(g.backdropOpacity == 1.0)
                #expect(g.shouldShowWindowShadow == true)
            }
        }
    }
}
