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
                                    #expect(g.innerGap.isFinite && g.innerGap >= 2.0)
                                    #expect(abs(g.innerGap - max(2.0, g.sectionSpacing * 0.6)) < 0.0001)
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
                                        let innerDiameterCap = max(8.0, (g.radialDiameter - g.radialLineWidth * 2.0) * 0.44)
                                        #expect(g.primaryNumberFontSize <= innerDiameterCap + 0.001)
                                    case .bar:
                                        #expect(g.primaryNumberFontSize + g.barHeight <= g.availableCenterHeight + 0.001)
                                    case .segmented:
                                        #expect(g.primaryNumberFontSize + g.segmentedHeight <= g.availableCenterHeight + 0.001)
                                    case .numberOnly:
                                        let heroCap = min(
                                            g.availableCenterHeight * (showSecondaryStats ? 0.56 : 0.82),
                                            g.availableContentWidth * (showSecondaryStats ? 0.20 : 0.32)
                                        )
                                        #expect(g.primaryNumberFontSize <= heroCap + 0.001)
                                    }

                                    // Opacity decoupling invariants
                                    #expect(g.borderOpacityMultiplier == g.backdropOpacity)
                                    #expect(g.shouldRenderBackdrop == (g.backdropOpacity > 0.0))
                                    if opacity <= AppearanceSettings.backdropHideThreshold {
                                        #expect(g.backdropOpacity == 0.0)
                                        #expect(g.shouldRenderBackdrop == false)
                                    } else {
                                        #expect(g.backdropOpacity == opacity)
                                        #expect(g.shouldRenderBackdrop == true)
                                    }
                                    #expect(g.shouldShowShadow == (opacity > 0.08))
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

    @Test("Ring and Arc Gauge Scale and Number Scale remain independent and Number Scale stays monotonic across 0.65...1.60")
    func radialScaleIndependenceAndMonotonicNumberScale() {
        for size in [CardSize.standard, CardSize.large] {
            for showGraphs in Self.testBools {
                for showSecondaryStats in Self.testBools {
                    for gaugeStyle in [GaugeStyle.ring, GaugeStyle.arc] {
                        // Changing Gauge Scale resizes radialDiameter without changing primaryNumberFontSize
                        // when the ring is large enough to fit the number comfortably.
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
                        #expect(abs(smallGauge.primaryNumberFontSize - defaultGauge.primaryNumberFontSize) < 0.001)
                        #expect(abs(defaultGauge.primaryNumberFontSize - largeGauge.primaryNumberFontSize) < 0.001)

                        // Number Scale increases strictly monotonically across 0.65 -> 1.0 -> 1.3 -> 1.6 without early saturation
                        let scaleSteps = [0.65, 1.0, 1.3, 1.6]
                        let solvedFonts = scaleSteps.map { scale in
                            CardVisualGeometry.solve(
                                for: size,
                                appearance: AppearanceSettings(
                                    showGraphs: showGraphs,
                                    showSecondaryStats: showSecondaryStats,
                                    gaugeStyle: gaugeStyle,
                                    numberScale: scale,
                                    gaugeScale: 1.0
                                )
                            ).primaryNumberFontSize
                        }
                        #expect(solvedFonts[0] < solvedFonts[1])
                        #expect(solvedFonts[1] < solvedFonts[2])
                        #expect(solvedFonts[2] < solvedFonts[3])
                    }
                }
            }
        }
    }

    @Test("Number Only with secondary stats caps hero font width budget at 20% to prevent starving detail lines")
    func numberOnlySecondaryStatsWidthBudgetRegression() {
        for size in [CardSize.standard, CardSize.maximum] {
            for showGraphs in Self.testBools {
                let g = CardVisualGeometry.solve(
                    for: size,
                    appearance: AppearanceSettings(
                        showGraphs: showGraphs,
                        showSecondaryStats: true,
                        gaugeStyle: .numberOnly,
                        numberScale: 1.6
                    )
                )
                #expect(g.primaryNumberFontSize <= g.availableContentWidth * 0.20 + 0.001)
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
        #expect(zero.shouldRenderBackdrop == false)
        #expect(zero.borderOpacityMultiplier == 0.0)
        #expect(zero.shouldShowShadow == false)

        let twoPercent = CardVisualGeometry.solve(
            for: .standard,
            appearance: AppearanceSettings(backgroundOpacity: AppearanceSettings.backdropHideThreshold)
        )
        #expect(twoPercent.backdropOpacity == 0.0)
        #expect(twoPercent.shouldRenderBackdrop == false)
        #expect(twoPercent.borderOpacityMultiplier == 0.0)
        #expect(twoPercent.shouldShowShadow == false)

        let eightPercent = CardVisualGeometry.solve(
            for: .standard,
            appearance: AppearanceSettings(backgroundOpacity: 0.08)
        )
        #expect(eightPercent.backdropOpacity == 0.08)
        #expect(eightPercent.shouldRenderBackdrop == true)
        #expect(eightPercent.borderOpacityMultiplier == 0.08)
        #expect(eightPercent.shouldShowShadow == false)

        let ninePercent = CardVisualGeometry.solve(
            for: .standard,
            appearance: AppearanceSettings(backgroundOpacity: 0.09)
        )
        #expect(ninePercent.shouldRenderBackdrop == true)
        #expect(ninePercent.shouldShowShadow == true)

        let thirtyPercent = CardVisualGeometry.solve(
            for: .standard,
            appearance: AppearanceSettings(backgroundOpacity: 0.30)
        )
        #expect(thirtyPercent.shouldRenderBackdrop == true)
        #expect(thirtyPercent.shouldShowShadow == true)

        let half = CardVisualGeometry.solve(
            for: .standard,
            appearance: AppearanceSettings(backgroundOpacity: 0.5)
        )
        #expect(half.backdropOpacity == 0.5)
        #expect(half.shouldRenderBackdrop == true)
        #expect(half.borderOpacityMultiplier == 0.5)
        #expect(half.shouldShowShadow == true)

        let full = CardVisualGeometry.solve(
            for: .standard,
            appearance: AppearanceSettings(backgroundOpacity: 1.0)
        )
        #expect(full.backdropOpacity == 1.0)
        #expect(full.shouldRenderBackdrop == true)
        #expect(full.borderOpacityMultiplier == 1.0)
        #expect(full.shouldShowShadow == true)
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
                #expect(g.shouldRenderBackdrop == true)
                #expect(g.shouldShowShadow == true)
            }
        }
    }
}
