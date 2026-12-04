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

/// Responsive layout metrics computed from a Card's live dimensions and Appearance settings.
private struct CardLayoutMetrics {
    let width: CGFloat
    let height: CGFloat
    let cornerRadius: CGFloat
    let horizontalPadding: CGFloat
    let verticalPadding: CGFloat
    let headerHeight: CGFloat
    let headerSpacing: CGFloat
    let sectionGap: CGFloat
    let iconFontSize: CGFloat
    let titleFontSize: CGFloat
    let badgeFontSize: CGFloat
    let primaryDetailFontSize: CGFloat
    let secondaryDetailFontSize: CGFloat
    let ringDiameter: CGFloat
    let ringLineWidth: CGFloat
    let middleHorizontalSpacing: CGFloat
    let useShortTitle: Bool
    let useCompactMemoryBreakdown: Bool

    init(width: CGFloat, height: CGFloat, appearance: AppearanceSettings) {
        self.width = width
        self.height = height

        let minW = CGFloat(CardSize.minimum.width)
        let maxW = CGFloat(CardSize.maximum.width)
        let minH = CGFloat(CardSize.minimum.height)
        let maxH = CGFloat(CardSize.maximum.height)

        let wRatio = Self.clamp01((width - minW) / max(1, maxW - minW))
        let hRatio = Self.clamp01((height - minH) / max(1, maxH - minH))
        let scale = 0.45 * wRatio + 0.55 * hRatio
        let minRatio = min(wRatio, hRatio)

        self.cornerRadius = Self.lerp(13, 22, minRatio)
        self.horizontalPadding = Self.lerp(8, 18, wRatio)
        self.verticalPadding = Self.lerp(6, 15, hRatio)
        self.headerHeight = Self.lerp(14, 24, hRatio)
        self.headerSpacing = Self.lerp(4, 7, wRatio)
        self.sectionGap = Self.lerp(3, 10, hRatio)

        self.iconFontSize = Self.lerp(9.0, 13.5, scale)
        self.titleFontSize = Self.lerp(10.0, 15.0, scale)
        self.badgeFontSize = Self.lerp(8.5, 11.5, scale)
        self.primaryDetailFontSize = Self.lerp(9.5, 14.5, scale)
        self.secondaryDetailFontSize = Self.lerp(8.5, 12.5, scale)
        self.middleHorizontalSpacing = Self.lerp(7, 15, wRatio)

        self.useShortTitle = width < 194
        self.useCompactMemoryBreakdown = width < 210

        let innerHeight = max(24, height - verticalPadding * 2)
        let innerWidth = max(40, width - horizontalPadding * 2)
        let bodyHeight = max(24, innerHeight - headerHeight - sectionGap)

        let targetRing: CGFloat
        switch (appearance.showGraphs, appearance.showSecondaryStats) {
        case (true, true):
            // Reserve clean space for the rolling sparkline below the ring + stats row.
            let maxRingForSparkline = max(32, bodyHeight - sectionGap - max(18, bodyHeight * 0.34))
            let preferredRing = Self.lerp(34, 68, minRatio)
            let maxRingForWidth = innerWidth * 0.34
            targetRing = min(preferredRing, maxRingForSparkline, maxRingForWidth)

        case (true, false):
            // Centered ring above sparkline with slightly more breathing room.
            let maxRingForSparkline = max(34, bodyHeight - sectionGap - max(18, bodyHeight * 0.34))
            let preferredRing = Self.lerp(36, 76, minRatio)
            targetRing = min(preferredRing, maxRingForSparkline, innerWidth * 0.56)

        case (false, true):
            // No sparkline: center ring + stats row comfortably in the full body height.
            let preferredRing = Self.lerp(40, 82, minRatio)
            targetRing = min(preferredRing, bodyHeight - 4, innerWidth * 0.38)

        case (false, false):
            // Ultra-minimal Card: prominently centered ring filling the balanced glass frame.
            let preferredRing = Self.lerp(44, 112, minRatio)
            targetRing = min(preferredRing, bodyHeight - 4, innerWidth * 0.62)
        }

        self.ringDiameter = max(32, targetRing.rounded())
        self.ringLineWidth = max(3.2, min(7.0, self.ringDiameter * 0.095))
    }

    private static func clamp01(_ value: CGFloat) -> CGFloat {
        min(1, max(0, value))
    }

    private static func lerp(_ start: CGFloat, _ end: CGFloat, _ t: CGFloat) -> CGFloat {
        start + (end - start) * t
    }
}

/// A single frosted-glass desktop Card rendering one Metric Kind with its circular progress ring,
/// optional secondary detail readouts, optional rolling 60-sample sparkline, and Arrange Mode controls.
/// Defaults to pure monochrome frosted glass with zero colored glow.
struct GlassCardView: View {
    let metric: MetricKind
    let sample: TelemetrySample
    let history: [Double]
    let screenPoint: ScreenPoint
    let isArrangeMode: Bool
    let spots: [Spot]
    let actions: CardActionHandlers
    let appearance: AppearanceSettings
    let cardSize: CardSize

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
        cardSize: CardSize = .standard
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
    }

    private var palette: CardPalette {
        CardPalette(theme: appearance.colorTheme)
    }

    var body: some View {
        let clampedCardSize = cardSize.clamped()

        GeometryReader { proxy in
            let width = proxy.size.width > 1 ? proxy.size.width : CGFloat(clampedCardSize.width)
            let height = proxy.size.height > 1 ? proxy.size.height : CGFloat(clampedCardSize.height)
            let metrics = CardLayoutMetrics(width: width, height: height, appearance: appearance)
            let liveCardSize = CardSize(width: Double(width), height: Double(height)).clamped()
            let cardShape = RoundedRectangle(cornerRadius: metrics.cornerRadius, style: .continuous)

            ZStack {
                // Native frosted-glass vibrancy surface
                VisualEffectBlurView(
                    material: .hudWindow,
                    blendingMode: .behindWindow,
                    state: .active
                )

                // Subtle neutral glass surface sheen (zero color, zero glow)
                glassSheenOverlay

                // Primary responsive Card layout
                cardBody(metrics: metrics)
                    .padding(.horizontal, metrics.horizontalPadding)
                    .padding(.vertical, metrics.verticalPadding)

                // Arrange Mode controls and live coordinate/dimension readout
                if isArrangeMode {
                    arrangeModeOverlay(metrics: metrics, liveSize: liveCardSize)
                        .transition(.opacity.combined(with: .scale(scale: 0.98)))
                }
            }
            .frame(width: width, height: height)
            .clipShape(cardShape)
            .overlay {
                borderOverlay(shape: cardShape)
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
    private func cardBody(metrics: CardLayoutMetrics) -> some View {
        VStack(spacing: 0) {
            headerRow(metrics: metrics)
                .padding(.bottom, metrics.sectionGap)

            if appearance.showGraphs {
                middleSection(metrics: metrics)
                    .padding(.bottom, metrics.sectionGap)

                SparklineView(values: history, palette: palette)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .opacity(isArrangeMode ? 0.24 : 1.0)
                    .animation(.easeInOut(duration: 0.2), value: isArrangeMode)
            } else {
                Spacer(minLength: 0)
                middleSection(metrics: metrics)
                Spacer(minLength: 0)
            }
        }
    }

    @ViewBuilder
    private func middleSection(metrics: CardLayoutMetrics) -> some View {
        if appearance.showSecondaryStats {
            HStack(spacing: metrics.middleHorizontalSpacing) {
                ringView(metrics: metrics)

                VStack(alignment: .leading, spacing: max(2, metrics.sectionGap * 0.45)) {
                    primaryDetailLine(metrics: metrics)
                    secondaryDetailLine(metrics: metrics)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(height: metrics.ringDiameter)
        } else {
            ringView(metrics: metrics)
                .frame(maxWidth: .infinity, alignment: .center)
                .frame(height: metrics.ringDiameter)
        }
    }

    // MARK: - Glass Surface & Borders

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

    private func borderOverlay(shape: RoundedRectangle) -> some View {
        shape
            .strokeBorder(
                isArrangeMode ? palette.arrangeBorder : palette.border,
                lineWidth: isArrangeMode ? 1.5 : 1.0
            )
            .allowsHitTesting(false)
    }

    // MARK: - Header Row

    private func headerRow(metrics: CardLayoutMetrics) -> some View {
        HStack(spacing: metrics.headerSpacing) {
            Image(systemName: metric.symbolName)
                .font(.system(size: metrics.iconFontSize, weight: .semibold))
                .foregroundStyle(palette.accent)

            Text(metrics.useShortTitle ? metric.shortTitle : metric.title)
                .font(.system(size: metrics.titleFontSize, weight: .semibold, design: .rounded))
                .foregroundStyle(palette.foreground)
                .lineLimit(1)
                .minimumScaleFactor(0.8)

            Spacer(minLength: 4)

            if isArrangeMode {
                Image(systemName: "line.3.horizontal")
                    .font(.system(size: max(8.5, metrics.iconFontSize - 1), weight: .semibold))
                    .foregroundStyle(palette.secondaryForeground)
                    .help("Drag Card to reposition")
            }

            if appearance.showSecondaryStats {
                headerBadge(metrics: metrics)
            }
        }
        .frame(height: metrics.headerHeight)
    }

    @ViewBuilder
    private func headerBadge(metrics: CardLayoutMetrics) -> some View {
        switch metric {
        case .cpu:
            let cores = sample.cpu.coreCount
            let label = cores > 0 ? "\(cores) \(cores == 1 ? "core" : "cores")" : "CPU"
            statusPill(text: label, metrics: metrics, isMuted: false)

        case .memory:
            statusPill(text: sample.memory.pressure.label, metrics: metrics, isMuted: false)

        case .gpu:
            if sample.gpu.isAvailable {
                statusPill(text: "Active", metrics: metrics, isMuted: false)
            } else {
                statusPill(text: "N/A", metrics: metrics, isMuted: true)
            }

        case .power:
            statusPill(text: sample.power.thermalLevel.label, metrics: metrics, isMuted: false)
        }
    }

    private func statusPill(text: String, metrics: CardLayoutMetrics, isMuted: Bool) -> some View {
        Text(text)
            .font(.system(size: metrics.badgeFontSize, weight: .semibold, design: .rounded))
            .monospacedDigit()
            .foregroundStyle(isMuted ? palette.secondaryForeground : palette.badgeForeground)
            .padding(.horizontal, metrics.width < 190 ? 5 : 6.5)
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

    // MARK: - Ring & Detail Readouts

    @ViewBuilder
    private func ringView(metrics: CardLayoutMetrics) -> some View {
        switch metric {
        case .cpu:
            MetricRingView(
                progress: sample.cpu.totalUtilization,
                valueText: "\(Int(sample.cpu.totalPercent.rounded()))%",
                palette: palette,
                diameter: metrics.ringDiameter,
                lineWidth: metrics.ringLineWidth
            )

        case .memory:
            MetricRingView(
                progress: sample.memory.utilization,
                valueText: "\(Int(sample.memory.percent.rounded()))%",
                palette: palette,
                diameter: metrics.ringDiameter,
                lineWidth: metrics.ringLineWidth
            )

        case .gpu:
            if sample.gpu.isAvailable {
                MetricRingView(
                    progress: sample.gpu.deviceUtilization,
                    valueText: "\(Int(sample.gpu.devicePercent.rounded()))%",
                    palette: palette,
                    diameter: metrics.ringDiameter,
                    lineWidth: metrics.ringLineWidth
                )
            } else {
                MetricRingView(
                    progress: 0,
                    valueText: "N/A",
                    palette: palette,
                    diameter: metrics.ringDiameter,
                    lineWidth: metrics.ringLineWidth,
                    isDimmed: true
                )
            }

        case .power:
            if let battery = sample.power.batteryPercent {
                MetricRingView(
                    progress: battery / 100.0,
                    valueText: "\(Int(battery.rounded()))%",
                    palette: palette,
                    diameter: metrics.ringDiameter,
                    lineWidth: metrics.ringLineWidth
                )
            } else {
                let thermal = sample.power.thermalLevel
                MetricRingView(
                    progress: thermal.normalizedLevel,
                    valueText: Self.thermalRingLabel(thermal),
                    palette: palette,
                    diameter: metrics.ringDiameter,
                    lineWidth: metrics.ringLineWidth
                )
            }
        }
    }

    @ViewBuilder
    private func primaryDetailLine(metrics: CardLayoutMetrics) -> some View {
        switch metric {
        case .cpu:
            let userPct = Int(sample.cpu.userPercent.rounded())
            let sysPct = Int(sample.cpu.systemPercent.rounded())
            Text("User \(userPct)% · Sys \(sysPct)%")
                .font(.system(size: metrics.primaryDetailFontSize, weight: .medium, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(palette.foreground)
                .lineLimit(1)
                .minimumScaleFactor(0.72)

        case .memory:
            Text("\(Self.formatOneDecimal(sample.memory.usedGB)) / \(Self.formatOneDecimal(sample.memory.totalGB)) GB")
                .font(.system(size: metrics.primaryDetailFontSize, weight: .medium, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(palette.foreground)
                .lineLimit(1)
                .minimumScaleFactor(0.72)

        case .gpu:
            Text(gpuPrimarySubtitle(sample.gpu))
                .font(.system(size: metrics.primaryDetailFontSize, weight: .medium, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(sample.gpu.isAvailable ? palette.foreground : palette.secondaryForeground)
                .lineLimit(1)
                .minimumScaleFactor(0.72)

        case .power:
            HStack(spacing: 4) {
                Image(systemName: powerSourceSymbol(sample.power))
                    .font(.system(size: max(8.5, metrics.primaryDetailFontSize - 1.5), weight: .semibold))
                    .foregroundStyle(palette.accent)

                Text(powerPrimarySubtitle(sample.power))
                    .font(.system(size: metrics.primaryDetailFontSize, weight: .medium, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(palette.foreground)
                    .lineLimit(1)
                    .minimumScaleFactor(0.72)
            }
        }
    }

    @ViewBuilder
    private func secondaryDetailLine(metrics: CardLayoutMetrics) -> some View {
        switch metric {
        case .cpu:
            let idlePct = Int((sample.cpu.idleUtilization * 100.0).rounded())
            Text("Idle \(idlePct)%")
                .font(.system(size: metrics.secondaryDetailFontSize, weight: .regular, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(palette.secondaryForeground)
                .lineLimit(1)
                .minimumScaleFactor(0.75)

        case .memory:
            let memoryBreakdown: String = if metrics.useCompactMemoryBreakdown {
                "A \(Self.formatOneDecimal(sample.memory.activeGB)) · "
                    + "W \(Self.formatOneDecimal(sample.memory.wiredGB)) · "
                    + "C \(Self.formatOneDecimal(sample.memory.compressedGB))"
            } else {
                "Act \(Self.formatOneDecimal(sample.memory.activeGB)) · "
                    + "Wrd \(Self.formatOneDecimal(sample.memory.wiredGB)) · "
                    + "Cmp \(Self.formatOneDecimal(sample.memory.compressedGB)) GB"
            }
            Text(memoryBreakdown)
                .font(.system(size: max(8.0, metrics.secondaryDetailFontSize - 0.5), weight: .regular, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(palette.secondaryForeground)
                .lineLimit(1)
                .minimumScaleFactor(0.70)

        case .gpu:
            if sample.gpu.isAvailable {
                let text = formattedGPUMemory(sample.gpu) ?? "IOAccelerator live"
                Text(text)
                    .font(.system(size: metrics.secondaryDetailFontSize, weight: .regular, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(palette.secondaryForeground)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
            } else {
                Text("No GPU metrics exposed")
                    .font(.system(size: metrics.secondaryDetailFontSize, weight: .regular, design: .rounded))
                    .foregroundStyle(palette.secondaryForeground)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
            }

        case .power:
            Text(powerSecondarySubtitle(sample.power))
                .font(.system(size: metrics.secondaryDetailFontSize, weight: .regular, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(palette.secondaryForeground)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
        }
    }

    // MARK: - Arrange Mode Overlay

    private func arrangeModeOverlay(metrics: CardLayoutMetrics, liveSize: CardSize) -> some View {
        let isSingleRow = metrics.width >= 312
        let isUltraCompact = metrics.width < 208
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
                        coordinateAndSizeBadge(liveSize: liveSize, compact: false)
                        Spacer(minLength: 4)
                        arrangeActionButtons(iconOnly: false)
                    }
                } else {
                    VStack(spacing: isUltraCompact ? 3 : 4) {
                        if isUltraCompact {
                            coordinateAndSizeBadge(liveSize: liveSize, compact: true)
                                .frame(maxWidth: .infinity)
                        } else {
                            HStack(spacing: 4) {
                                coordinateOnlyBadge
                                Spacer(minLength: 2)
                                dimensionsBadge(liveSize: liveSize)
                            }
                        }

                        HStack(spacing: 4) {
                            arrangeActionButtons(iconOnly: isUltraCompact)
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
    private func arrangeActionButtons(iconOnly: Bool) -> some View {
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

    private func coordinateAndSizeBadge(liveSize: CardSize, compact: Bool) -> some View {
        HStack(spacing: 3) {
            if showCopiedFeedback {
                Image(systemName: "checkmark")
                    .font(.system(size: compact ? 8 : 9, weight: .semibold))
                    .foregroundStyle(palette.foreground)
                Text("Copied")
                    .font(.system(size: compact ? 9 : 10, weight: .semibold, design: .rounded))
                    .foregroundStyle(palette.foreground)
            } else {
                Text("\(ScreenCoordinateConverter.formatCoordinates(screenPoint)) · \(liveSize.formattedDimensions)")
                    .font(.system(size: compact ? 8.5 : 9.5, weight: .semibold, design: .monospaced))
                    .monospacedDigit()
                    .foregroundStyle(palette.foreground)
            }
        }
        .lineLimit(1)
        .minimumScaleFactor(0.68)
        .padding(.horizontal, compact ? 5 : 6)
        .frame(height: compact ? 16 : 20)
        .background(
            RoundedRectangle(cornerRadius: 5, style: .continuous)
                .fill(showCopiedFeedback ? palette.controlAccentFill : Color.black.opacity(0.22))
        )
    }

    private var coordinateOnlyBadge: some View {
        HStack(spacing: 3) {
            if showCopiedFeedback {
                Image(systemName: "checkmark")
                    .font(.system(size: 8.5, weight: .semibold))
                    .foregroundStyle(palette.foreground)
                Text("Copied")
                    .font(.system(size: 9.5, weight: .semibold, design: .rounded))
                    .foregroundStyle(palette.foreground)
            } else {
                Text(ScreenCoordinateConverter.formatCoordinates(screenPoint))
                    .font(.system(size: 9.5, weight: .semibold, design: .monospaced))
                    .monospacedDigit()
                    .foregroundStyle(palette.foreground)
            }
        }
        .lineLimit(1)
        .minimumScaleFactor(0.75)
        .padding(.horizontal, 6)
        .frame(height: 18)
        .background(
            RoundedRectangle(cornerRadius: 5, style: .continuous)
                .fill(showCopiedFeedback ? palette.controlAccentFill : Color.black.opacity(0.22))
        )
    }

    private func dimensionsBadge(liveSize: CardSize) -> some View {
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
