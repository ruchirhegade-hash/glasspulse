import GlassPulseCore
import SwiftUI

/// Default geometry constants shared by frosted-glass Cards and their desktop panel hosts.
enum CardMetrics {
    static let width: CGFloat = CGFloat(CardSize.standard.width)
    static let height: CGFloat = CGFloat(CardSize.standard.height)
    static let cornerRadius: CGFloat = 18
    static let size = CGSize(width: width, height: height)
}

/// Interactive Arrange Mode callbacks wired into `GlassCardView` by the coordinator.
struct CardActionHandlers: Sendable {
    var onCopyCoordinates: @MainActor @Sendable () -> Void
    var onSaveSpot: @MainActor @Sendable () -> Void
    var onSnapToSpot: @MainActor @Sendable (UUID) -> Void

    init(
        onCopyCoordinates: @escaping @MainActor @Sendable () -> Void = {},
        onSaveSpot: @escaping @MainActor @Sendable () -> Void = {},
        onSnapToSpot: @escaping @MainActor @Sendable (UUID) -> Void = { _ in }
    ) {
        self.onCopyCoordinates = onCopyCoordinates
        self.onSaveSpot = onSaveSpot
        self.onSnapToSpot = onSnapToSpot
    }
}

/// A single frosted-glass desktop Card rendering one Metric Kind with its Gauge,
/// optional secondary detail readouts, optional rolling 60-sample sparkline, and Arrange Mode controls.
/// Defaults to pure monochrome frosted glass with zero colored glow.
struct GlassCardView: View {
    private struct MetricReadout {
        let progress: Double
        let valueText: String
        let isDimmed: Bool
    }

    let metric: MetricKind
    let sample: TelemetrySample
    let history: [Double]
    let screenPoint: ScreenPoint
    let isArrangeMode: Bool
    let spots: [Spot]
    let actions: CardActionHandlers
    let appearance: AppearanceSettings
    let cardSize: CardSize
    let usesSystemVibrancy: Bool

    @State private var showCopiedFeedback = false
    @State private var copiedResetTask: Task<Void, Never>?

    init(
        metric: MetricKind,
        sample: TelemetrySample,
        history: [Double],
        screenPoint: ScreenPoint,
        isArrangeMode: Bool,
        spots: [Spot] = [],
        actions: CardActionHandlers = CardActionHandlers(),
        appearance: AppearanceSettings = .default,
        cardSize: CardSize = .standard,
        usesSystemVibrancy: Bool = true
    ) {
        self.metric = metric
        self.sample = sample
        self.history = history
        self.screenPoint = screenPoint
        self.isArrangeMode = isArrangeMode
        self.spots = spots
        self.actions = actions
        self.appearance = appearance
        self.cardSize = cardSize.clamped()
        self.usesSystemVibrancy = usesSystemVibrancy
    }

    var body: some View {
        let clampedCardSize = cardSize.clamped()

        GeometryReader { proxy in
            let width = proxy.size.width > 1 ? proxy.size.width : CGFloat(clampedCardSize.width)
            let height = proxy.size.height > 1 ? proxy.size.height : CGFloat(clampedCardSize.height)
            let liveCardSize = CardSize(width: Double(width), height: Double(height)).clamped()
            let geometry = CardVisualGeometry.solve(for: liveCardSize, appearance: appearance)
            let palette = CardPalette(
                theme: appearance.colorTheme,
                highContrast: geometry.usesLowOpacityContrastScrim
            )
            let cornerRadius = CGFloat(geometry.cornerRadius)
            let cardShape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)

            ZStack {
                // Decoupled frosted-glass backdrop (completely omitted at 0% Background Opacity when locked)
                backdropLayer(geometry: geometry, cornerRadius: cornerRadius)

                // Subtle neutral glass surface sheen scaled strictly by Background Opacity
                if geometry.borderOpacityMultiplier > 0.001 {
                    glassSheenOverlay
                        .opacity(geometry.borderOpacityMultiplier)
                }

                // Primary responsive Card layout (always 100% foreground legibility)
                cardBody(geometry: geometry, width: width, height: height, palette: palette)
                    .padding(.horizontal, CGFloat(geometry.horizontalPadding))
                    .padding(.vertical, CGFloat(geometry.verticalPadding))

                // Arrange Mode controls and live coordinate/dimension readout
                if isArrangeMode {
                    arrangeModeOverlay(width: width, liveSize: liveCardSize, palette: palette)
                        .transition(.opacity.combined(with: .scale(scale: 0.98)))
                }
            }
            .frame(width: width, height: height)
            .clipShape(cardShape)
            .overlay {
                borderOverlay(shape: cardShape, geometry: geometry, palette: palette)
            }
            .animation(.easeInOut(duration: 0.2), value: isArrangeMode)
        }
        .frame(
            minWidth: CGFloat(CardSize.minimum.width),
            idealWidth: CGFloat(clampedCardSize.width),
            maxWidth: .infinity,
            minHeight: CGFloat(CardSize.minimum.height),
            idealHeight: CGFloat(clampedCardSize.height),
            maxHeight: .infinity
        )
        .onDisappear {
            copiedResetTask?.cancel()
            copiedResetTask = nil
        }
    }

    // MARK: - Responsive Card Body

    @ViewBuilder
    private func cardBody(
        geometry: CardVisualGeometry,
        width: CGFloat,
        height: CGFloat,
        palette: CardPalette
    ) -> some View {
        let sectionSpacing = CGFloat(geometry.sectionSpacing)

        VStack(spacing: 0) {
            headerRow(geometry: geometry, width: width, palette: palette)
                .padding(.bottom, sectionSpacing)

            if appearance.showGraphs {
                middleSection(geometry: geometry, width: width, height: height, palette: palette)
                    .frame(height: CGFloat(geometry.availableCenterHeight))
                    .padding(.bottom, sectionSpacing)

                SparklineView(values: history, palette: palette)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .opacity(isArrangeMode ? 0.24 : 1.0)
                    .animation(.easeInOut(duration: 0.2), value: isArrangeMode)
            } else {
                middleSection(geometry: geometry, width: width, height: height, palette: palette)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
    }

    @ViewBuilder
    private func middleSection(
        geometry: CardVisualGeometry,
        width: CGFloat,
        height: CGFloat,
        palette: CardPalette
    ) -> some View {
        let readout = metricReadout()
        let isCompact = width < 194 || height < 110
        let horizontalSpacing = max(7, min(15, CGFloat(geometry.horizontalPadding) * 0.85))

        switch appearance.gaugeStyle {
        case .ring, .arc:
            if appearance.showSecondaryStats {
                HStack(spacing: horizontalSpacing) {
                    MetricGaugeView(
                        style: appearance.gaugeStyle,
                        progress: readout.progress,
                        valueText: readout.valueText,
                        palette: palette,
                        geometry: geometry,
                        isCompact: isCompact,
                        isDimmed: readout.isDimmed
                    )

                    detailLinesStack(
                        geometry: geometry,
                        width: width,
                        palette: palette,
                        alignment: .leading,
                        showSecondLine: true
                    )
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
            } else {
                MetricGaugeView(
                    style: appearance.gaugeStyle,
                    progress: readout.progress,
                    valueText: readout.valueText,
                    palette: palette,
                    geometry: geometry,
                    isCompact: isCompact,
                    isDimmed: readout.isDimmed
                )
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
            }

        case .bar, .segmented:
            if appearance.showSecondaryStats {
                let gaugeHeight = appearance.gaugeStyle == .bar ? geometry.barHeight : geometry.segmentedHeight
                let innerGap = max(2.0, geometry.sectionSpacing * 0.6)
                let remainingHeight = geometry.availableCenterHeight - gaugeHeight - innerGap
                let showSecondLine = remainingHeight >= 21.0

                MetricGaugeView(
                    style: appearance.gaugeStyle,
                    progress: readout.progress,
                    valueText: readout.valueText,
                    palette: palette,
                    geometry: geometry,
                    isCompact: isCompact,
                    isDimmed: readout.isDimmed
                ) {
                    detailLinesStack(
                        geometry: geometry,
                        width: width,
                        palette: palette,
                        alignment: .trailing,
                        showSecondLine: showSecondLine
                    )
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
            } else {
                MetricGaugeView(
                    style: appearance.gaugeStyle,
                    progress: readout.progress,
                    valueText: readout.valueText,
                    palette: palette,
                    geometry: geometry,
                    isCompact: isCompact,
                    isDimmed: readout.isDimmed
                )
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
            }

        case .numberOnly:
            if appearance.showSecondaryStats {
                HStack(spacing: horizontalSpacing) {
                    MetricGaugeView(
                        style: .numberOnly,
                        progress: readout.progress,
                        valueText: readout.valueText,
                        palette: palette,
                        geometry: geometry,
                        isCompact: isCompact,
                        isDimmed: readout.isDimmed
                    )
                    .layoutPriority(1)

                    detailLinesStack(
                        geometry: geometry,
                        width: width,
                        palette: palette,
                        alignment: .leading,
                        showSecondLine: true
                    )
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
            } else {
                MetricGaugeView(
                    style: .numberOnly,
                    progress: readout.progress,
                    valueText: readout.valueText,
                    palette: palette,
                    geometry: geometry,
                    isCompact: isCompact,
                    isDimmed: readout.isDimmed
                )
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
            }
        }
    }

    @ViewBuilder
    private func detailLinesStack(
        geometry: CardVisualGeometry,
        width: CGFloat,
        palette: CardPalette,
        alignment: HorizontalAlignment,
        showSecondLine: Bool
    ) -> some View {
        let lineSpacing = max(1.5, CGFloat(geometry.sectionSpacing) * 0.45)

        VStack(alignment: alignment, spacing: lineSpacing) {
            primaryDetailLine(geometry: geometry, palette: palette)
            if showSecondLine {
                secondaryDetailLine(geometry: geometry, width: width, palette: palette)
            }
        }
    }

    // MARK: - Glass Surface & Borders

    @ViewBuilder
    private func backdropLayer(geometry: CardVisualGeometry, cornerRadius: CGFloat) -> some View {
        if geometry.backdropOpacity > 0.02 {
            if usesSystemVibrancy {
                VisualEffectBlurView(
                    material: .hudWindow,
                    blendingMode: .behindWindow,
                    state: .active,
                    cornerRadius: cornerRadius,
                    opacity: geometry.backdropOpacity
                )
            } else {
                ZStack {
                    Color.black.opacity(0.28 * geometry.backdropOpacity)
                    Color.white.opacity(0.11 * geometry.backdropOpacity)
                }
                .allowsHitTesting(false)
            }
        } else if isArrangeMode {
            // Nearly invisible hit surface active only in Arrange Mode so 0%-opacity Cards remain draggable.
            Color.white.opacity(0.01)
        }
    }

    private var glassSheenOverlay: some View {
        LinearGradient(
            colors: [
                Color.white.opacity(0.08),
                Color.white.opacity(0.015),
                Color.black.opacity(0.05),
            ],
            startPoint: .top,
            endPoint: .bottom
        )
        .allowsHitTesting(false)
    }

    private func borderOverlay(
        shape: RoundedRectangle,
        geometry: CardVisualGeometry,
        palette: CardPalette
    ) -> some View {
        Group {
            if isArrangeMode {
                shape
                    .strokeBorder(palette.arrangeBorder, lineWidth: 1.5)
            } else if geometry.borderOpacityMultiplier > 0.001 {
                shape
                    .strokeBorder(
                        palette.border.opacity(geometry.borderOpacityMultiplier),
                        lineWidth: 1.0
                    )
            }
        }
        .allowsHitTesting(false)
    }

    // MARK: - Header Row

    private func headerRow(
        geometry: CardVisualGeometry,
        width: CGFloat,
        palette: CardPalette
    ) -> some View {
        let useShortTitle = width < 194
        let headerSpacing: CGFloat = useShortTitle ? 4 : 6
        let iconFontSize = CGFloat(geometry.headerIconSize)
        let titleFontSize = CGFloat(geometry.headerFontSize)

        return HStack(spacing: headerSpacing) {
            Image(systemName: metric.symbolName)
                .font(.system(size: iconFontSize, weight: .semibold))
                .foregroundStyle(palette.accent)

            Text(useShortTitle ? metric.shortTitle : metric.title)
                .font(.system(size: titleFontSize, weight: .semibold, design: .rounded))
                .foregroundStyle(palette.foreground)
                .lineLimit(1)
                .minimumScaleFactor(0.8)

            Spacer(minLength: 4)

            if isArrangeMode {
                Image(systemName: "line.3.horizontal")
                    .font(.system(size: max(8.5, iconFontSize - 1), weight: .semibold))
                    .foregroundStyle(palette.secondaryForeground)
                    .help("Drag Card to reposition")
            }

            if appearance.showSecondaryStats {
                headerBadge(geometry: geometry, width: width, palette: palette)
            }
        }
        .frame(height: CGFloat(geometry.headerHeight))
    }

    @ViewBuilder
    private func headerBadge(
        geometry: CardVisualGeometry,
        width: CGFloat,
        palette: CardPalette
    ) -> some View {
        switch metric {
        case .cpu:
            let cores = sample.cpu.coreCount
            let label = cores > 0 ? "\(cores) \(cores == 1 ? "core" : "cores")" : "CPU"
            statusPill(text: label, geometry: geometry, width: width, palette: palette, isMuted: false)

        case .memory:
            statusPill(text: sample.memory.pressure.label, geometry: geometry, width: width, palette: palette, isMuted: false)

        case .gpu:
            if sample.gpu.isAvailable {
                statusPill(text: "Active", geometry: geometry, width: width, palette: palette, isMuted: false)
            } else {
                statusPill(text: "N/A", geometry: geometry, width: width, palette: palette, isMuted: true)
            }

        case .power:
            statusPill(text: sample.power.thermalLevel.label, geometry: geometry, width: width, palette: palette, isMuted: false)
        }
    }

    private func statusPill(
        text: String,
        geometry: CardVisualGeometry,
        width: CGFloat,
        palette: CardPalette,
        isMuted: Bool
    ) -> some View {
        let badgeFontSize = max(8.5, min(11.5, CGFloat(geometry.headerFontSize) * 0.78))

        return Text(text)
            .font(.system(size: badgeFontSize, weight: .semibold, design: .rounded))
            .monospacedDigit()
            .foregroundStyle(isMuted ? palette.secondaryForeground : palette.badgeForeground)
            .padding(.horizontal, width < 190 ? 5 : 6.5)
            .padding(.vertical, 1.5)
            .background(
                Capsule(style: .continuous)
                    .fill(isMuted ? Color.white.opacity(0.07) : palette.badgeFill)
            )
            .overlay(
                Capsule(style: .continuous)
                    .strokeBorder(
                        isMuted ? Color.white.opacity(0.12) : palette.badgeBorder,
                        lineWidth: 0.5
                    )
            )
            .lineLimit(1)
            .minimumScaleFactor(0.8)
    }

    // MARK: - Gauge & Detail Readouts

    private func metricReadout() -> MetricReadout {
        switch metric {
        case .cpu:
            return MetricReadout(
                progress: sample.cpu.totalUtilization,
                valueText: "\(Int(sample.cpu.totalPercent.rounded()))%",
                isDimmed: false
            )

        case .memory:
            return MetricReadout(
                progress: sample.memory.utilization,
                valueText: "\(Int(sample.memory.percent.rounded()))%",
                isDimmed: false
            )

        case .gpu:
            if sample.gpu.isAvailable {
                return MetricReadout(
                    progress: sample.gpu.deviceUtilization,
                    valueText: "\(Int(sample.gpu.devicePercent.rounded()))%",
                    isDimmed: false
                )
            }
            return MetricReadout(progress: 0, valueText: "N/A", isDimmed: true)

        case .power:
            if let battery = sample.power.batteryPercent {
                return MetricReadout(
                    progress: battery / 100.0,
                    valueText: "\(Int(battery.rounded()))%",
                    isDimmed: false
                )
            }
            let thermal = sample.power.thermalLevel
            return MetricReadout(
                progress: thermal.normalizedLevel,
                valueText: Self.thermalRingLabel(thermal),
                isDimmed: false
            )
        }
    }

    @ViewBuilder
    private func primaryDetailLine(
        geometry: CardVisualGeometry,
        palette: CardPalette
    ) -> some View {
        let fontSize = CGFloat(geometry.primaryDetailFontSize)

        switch metric {
        case .cpu:
            let userPct = Int(sample.cpu.userPercent.rounded())
            let sysPct = Int(sample.cpu.systemPercent.rounded())
            Text("User \(userPct)% · Sys \(sysPct)%")
                .font(.system(size: fontSize, weight: .medium, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(palette.foreground)
                .lineLimit(1)
                .minimumScaleFactor(0.72)

        case .memory:
            Text("\(Self.formatOneDecimal(sample.memory.usedGB)) / \(Self.formatOneDecimal(sample.memory.totalGB)) GB")
                .font(.system(size: fontSize, weight: .medium, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(palette.foreground)
                .lineLimit(1)
                .minimumScaleFactor(0.72)

        case .gpu:
            Text(gpuPrimarySubtitle(sample.gpu))
                .font(.system(size: fontSize, weight: .medium, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(sample.gpu.isAvailable ? palette.foreground : palette.secondaryForeground)
                .lineLimit(1)
                .minimumScaleFactor(0.72)

        case .power:
            HStack(spacing: 4) {
                Image(systemName: powerSourceSymbol(sample.power))
                    .font(.system(size: max(8.5, fontSize - 1.5), weight: .semibold))
                    .foregroundStyle(palette.accent)

                Text(powerPrimarySubtitle(sample.power))
                    .font(.system(size: fontSize, weight: .medium, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(palette.foreground)
                    .lineLimit(1)
                    .minimumScaleFactor(0.72)
            }
        }
    }

    @ViewBuilder
    private func secondaryDetailLine(
        geometry: CardVisualGeometry,
        width: CGFloat,
        palette: CardPalette
    ) -> some View {
        let fontSize = CGFloat(geometry.secondaryDetailFontSize)
        let useCompactMemoryBreakdown = width < 210

        switch metric {
        case .cpu:
            let idlePct = Int((sample.cpu.idleUtilization * 100.0).rounded())
            Text("Idle \(idlePct)%")
                .font(.system(size: fontSize, weight: .regular, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(palette.secondaryForeground)
                .lineLimit(1)
                .minimumScaleFactor(0.75)

        case .memory:
            let memoryBreakdown: String = if useCompactMemoryBreakdown {
                "A \(Self.formatOneDecimal(sample.memory.activeGB)) · "
                    + "W \(Self.formatOneDecimal(sample.memory.wiredGB)) · "
                    + "C \(Self.formatOneDecimal(sample.memory.compressedGB))"
            } else {
                "Act \(Self.formatOneDecimal(sample.memory.activeGB)) · "
                    + "Wrd \(Self.formatOneDecimal(sample.memory.wiredGB)) · "
                    + "Cmp \(Self.formatOneDecimal(sample.memory.compressedGB)) GB"
            }
            Text(memoryBreakdown)
                .font(.system(size: max(8.0, fontSize - 0.5), weight: .regular, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(palette.secondaryForeground)
                .lineLimit(1)
                .minimumScaleFactor(0.70)

        case .gpu:
            if sample.gpu.isAvailable {
                let text = formattedGPUMemory(sample.gpu) ?? "IOAccelerator live"
                Text(text)
                    .font(.system(size: fontSize, weight: .regular, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(palette.secondaryForeground)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
            } else {
                Text("No GPU metrics exposed")
                    .font(.system(size: fontSize, weight: .regular, design: .rounded))
                    .foregroundStyle(palette.secondaryForeground)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
            }

        case .power:
            Text(powerSecondarySubtitle(sample.power))
                .font(.system(size: fontSize, weight: .regular, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(palette.secondaryForeground)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
        }
    }

    // MARK: - Arrange Mode Overlay

    private func arrangeModeOverlay(
        width: CGFloat,
        liveSize: CardSize,
        palette: CardPalette
    ) -> some View {
        let isSingleRow = width >= 312
        let isUltraCompact = width < 208
        let horizontalInset: CGFloat = isUltraCompact ? 6 : 8
        let bottomInset: CGFloat = isUltraCompact ? 5 : 7
        // Keep the bottom-right 16×16 drag-resize handle clear at every Card size.
        let trailingResizeClearance: CGFloat = 18

        return VStack(spacing: 0) {
            // Subtle top-center drag handle pill
            Capsule(style: .continuous)
                .fill(Color.white.opacity(0.42))
                .frame(width: isUltraCompact ? 20 : 28, height: 3)
                .padding(.top, isUltraCompact ? 3 : 4)

            Spacer(minLength: 0)

            Group {
                if isSingleRow {
                    HStack(spacing: 5) {
                        coordinateBadge(liveSize: liveSize, compact: false, palette: palette)
                        Spacer(minLength: 4)
                        arrangeActionButtons(iconOnly: false, palette: palette)
                    }
                } else {
                    VStack(spacing: isUltraCompact ? 3 : 4) {
                        if isUltraCompact {
                            coordinateBadge(liveSize: liveSize, compact: true, palette: palette)
                                .frame(maxWidth: .infinity)
                        } else {
                            HStack(spacing: 4) {
                                coordinateBadge(palette: palette)
                                Spacer(minLength: 2)
                                dimensionsBadge(liveSize: liveSize, palette: palette)
                            }
                        }

                        HStack(spacing: 4) {
                            arrangeActionButtons(iconOnly: isUltraCompact, palette: palette)
                        }
                        .frame(maxWidth: .infinity, alignment: .center)
                    }
                }
            }
            .padding(.horizontal, isUltraCompact ? 5 : 6)
            .padding(.vertical, isUltraCompact ? 4 : 5)
            .background(
                RoundedRectangle(cornerRadius: isUltraCompact ? 8 : 10, style: .continuous)
                    .fill(.ultraThinMaterial)
                    .overlay(
                        RoundedRectangle(cornerRadius: isUltraCompact ? 8 : 10, style: .continuous)
                            .strokeBorder(Color.white.opacity(0.18), lineWidth: 0.5)
                    )
            )
            .padding(.leading, horizontalInset)
            .padding(.trailing, trailingResizeClearance)
            .padding(.bottom, bottomInset)
        }
    }

    @ViewBuilder
    private func arrangeActionButtons(iconOnly: Bool, palette: CardPalette) -> some View {
        let buttonHeight: CGFloat = iconOnly ? 18 : 20

        Button {
            triggerCopyCoordinates()
        } label: {
            Image(systemName: showCopiedFeedback ? "checkmark" : "doc.on.doc")
                .font(.system(size: iconOnly ? 8.5 : 9.5, weight: .semibold))
                .foregroundStyle(palette.foreground)
                .frame(width: iconOnly ? 24 : 22, height: buttonHeight)
                .background(
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(showCopiedFeedback ? palette.controlAccentFill : palette.controlFill)
                )
        }
        .buttonStyle(.plain)
        .help("Copy top-left Screen Point (x, y)")

        Button {
            actions.onSaveSpot()
        } label: {
            HStack(spacing: 3) {
                Image(systemName: "bookmark.fill")
                    .font(.system(size: 8.5, weight: .semibold))
                if !iconOnly {
                    Text("Save")
                        .font(.system(size: 9.5, weight: .semibold, design: .rounded))
                }
            }
            .foregroundStyle(palette.foreground)
            .padding(.horizontal, iconOnly ? 7 : 6)
            .frame(height: buttonHeight)
            .background(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(palette.controlFill)
            )
        }
        .buttonStyle(.plain)
        .help("Save current Screen Point as a reusable Spot")

        Menu {
            if spots.isEmpty {
                Text("No saved Spots yet")
            } else {
                ForEach(spots) { spot in
                    Button {
                        actions.onSnapToSpot(spot.id)
                    } label: {
                        Text(Self.spotMenuLabel(spot))
                    }
                }
            }
        } label: {
            HStack(spacing: 2.5) {
                Image(systemName: "mappin.and.ellipse")
                    .font(.system(size: 8.5, weight: .semibold))
                if !iconOnly {
                    Text("Spots")
                        .font(.system(size: 9.5, weight: .semibold, design: .rounded))
                }
            }
            .foregroundStyle(palette.foreground)
            .padding(.horizontal, iconOnly ? 7 : 6)
            .frame(height: buttonHeight)
            .background(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(palette.controlAccentFill)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .strokeBorder(palette.controlAccentBorder, lineWidth: 0.5)
            )
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
        .help("Snap this Card to a saved Spot")
    }

    private func coordinateBadge(
        liveSize: CardSize? = nil,
        compact: Bool = false,
        palette: CardPalette
    ) -> some View {
        let formattedPoint = ScreenCoordinateConverter.formatCoordinates(screenPoint)
        let labelText = if let liveSize {
            "\(formattedPoint) · \(liveSize.formattedDimensions)"
        } else {
            formattedPoint
        }
        let iconSize: CGFloat = compact ? 8 : (liveSize == nil ? 8.5 : 9)
        let copiedSize: CGFloat = compact ? 9 : (liveSize == nil ? 9.5 : 10)
        let valueSize: CGFloat = compact ? 8.5 : 9.5
        let badgeHeight: CGFloat = compact ? 16 : (liveSize == nil ? 18 : 20)

        return HStack(spacing: 3) {
            if showCopiedFeedback {
                Image(systemName: "checkmark")
                    .font(.system(size: iconSize, weight: .semibold))
                    .foregroundStyle(palette.foreground)
                Text("Copied")
                    .font(.system(size: copiedSize, weight: .semibold, design: .rounded))
                    .foregroundStyle(palette.foreground)
            } else {
                Text(labelText)
                    .font(.system(size: valueSize, weight: .semibold, design: .monospaced))
                    .monospacedDigit()
                    .foregroundStyle(palette.foreground)
            }
        }
        .lineLimit(1)
        .minimumScaleFactor(liveSize == nil ? 0.75 : 0.68)
        .padding(.horizontal, compact ? 5 : 6)
        .frame(height: badgeHeight)
        .background(
            RoundedRectangle(cornerRadius: 5, style: .continuous)
                .fill(showCopiedFeedback ? palette.controlAccentFill : Color.black.opacity(0.22))
        )
    }

    private func dimensionsBadge(liveSize: CardSize, palette: CardPalette) -> some View {
        Text(liveSize.formattedDimensions)
            .font(.system(size: 9.5, weight: .medium, design: .monospaced))
            .monospacedDigit()
            .foregroundStyle(palette.secondaryForeground)
            .lineLimit(1)
            .minimumScaleFactor(0.75)
            .padding(.horizontal, 5.5)
            .frame(height: 18)
            .background(
                RoundedRectangle(cornerRadius: 5, style: .continuous)
                    .fill(Color.black.opacity(0.18))
            )
    }

    private func triggerCopyCoordinates() {
        actions.onCopyCoordinates()
        copiedResetTask?.cancel()
        withAnimation(.easeInOut(duration: 0.15)) {
            showCopiedFeedback = true
        }
        copiedResetTask = Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(1200))
            guard !Task.isCancelled else { return }
            withAnimation(.easeInOut(duration: 0.2)) {
                showCopiedFeedback = false
            }
        }
    }

    // MARK: - Metric Formatting Helpers

    private func gpuPrimarySubtitle(_ gpu: GPUMetrics) -> String {
        guard gpu.isAvailable else { return "GPU unavailable" }
        switch (gpu.rendererUtilization, gpu.tilerUtilization) {
        case let (rdr?, tlr?):
            return "Rdr \(Int((rdr * 100).rounded()))% · Tlr \(Int((tlr * 100).rounded()))%"
        case let (rdr?, nil):
            return "Rdr \(Int((rdr * 100).rounded()))%"
        case let (nil, tlr?):
            return "Tlr \(Int((tlr * 100).rounded()))%"
        case (nil, nil):
            return "Device \(Int(gpu.devicePercent.rounded()))%"
        }
    }

    private func formattedGPUMemory(_ gpu: GPUMetrics) -> String? {
        guard let bytes = gpu.inUseMemoryBytes ?? gpu.allocatedMemoryBytes else {
            return nil
        }
        let gb = Double(bytes) / 1_073_741_824.0
        return "\(Self.formatOneDecimal(gb)) GB GPU"
    }

    private func powerSourceSymbol(_ power: PowerThermalMetrics) -> String {
        if power.isCharging {
            return "bolt.fill"
        }
        if power.isExternalPowerConnected {
            return "powerplug.fill"
        }
        if let battery = power.batteryPercent {
            switch battery {
            case 80...:
                return "battery.100percent"
            case 55..<80:
                return "battery.75percent"
            case 30..<55:
                return "battery.50percent"
            default:
                return "battery.25percent"
            }
        }
        return "powerplug.fill"
    }

    private func powerPrimarySubtitle(_ power: PowerThermalMetrics) -> String {
        let wattsText: String
        if let watts = power.systemPowerWatts {
            wattsText = "\(Self.formatOneDecimal(watts)) W"
        } else if let adapter = power.adapterWatts {
            wattsText = "\(Int(adapter.rounded())) W AC"
        } else {
            wattsText = "-- W"
        }

        if let temp = power.temperatureCelsius {
            return "\(wattsText) · \(Self.formatOneDecimal(temp))°C"
        }
        return wattsText
    }

    private func powerSecondarySubtitle(_ power: PowerThermalMetrics) -> String {
        let status: String
        if power.isCharging {
            status = "Charging"
        } else if power.isExternalPowerConnected {
            status = power.batteryPercent == nil ? "AC Power" : "Plugged in"
        } else {
            status = "On Battery"
        }

        if let adapter = power.adapterWatts, power.isExternalPowerConnected, power.systemPowerWatts != nil {
            return "\(status) · \(Int(adapter.rounded()))W"
        }
        return status
    }

    private static func thermalRingLabel(_ level: ThermalLevel) -> String {
        switch level {
        case .nominal:
            "NOM"
        case .fair:
            "FAIR"
        case .serious:
            "HOT"
        case .critical:
            "CRIT"
        }
    }

    private static func formatOneDecimal(_ value: Double) -> String {
        let safe = value.isFinite ? value : 0.0
        return String(format: "%.1f", safe)
    }

    private static func spotMenuLabel(_ spot: Spot) -> String {
        "\(spot.name) · \(ScreenCoordinateConverter.formatCoordinates(spot.point))"
    }
}
