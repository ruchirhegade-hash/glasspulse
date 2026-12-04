import GlassPulseCore
import SwiftUI

/// Fixed geometry constants shared by frosted-glass Cards and their desktop panel hosts.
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

/// A single frosted-glass desktop Card rendering one Metric Kind with its circular progress ring,
/// tailored live readouts, rolling 60-sample sparkline, and Arrange Mode controls.
struct GlassCardView: View {
    let metric: MetricKind
    let sample: TelemetrySample
    let history: [Double]
    let screenPoint: ScreenPoint
    let isArrangeMode: Bool
    let spots: [Spot]
    let actions: CardActionHandlers

    @State private var showCopiedFeedback = false
    @State private var copiedResetTask: Task<Void, Never>?

    init(
        metric: MetricKind,
        sample: TelemetrySample,
        history: [Double],
        screenPoint: ScreenPoint,
        isArrangeMode: Bool,
        spots: [Spot] = [],
        actions: CardActionHandlers = CardActionHandlers()
    ) {
        self.metric = metric
        self.sample = sample
        self.history = history
        self.screenPoint = screenPoint
        self.isArrangeMode = isArrangeMode
        self.spots = spots
        self.actions = actions
    }

    private var cardShape: RoundedRectangle {
        RoundedRectangle(cornerRadius: CardMetrics.cornerRadius, style: .continuous)
    }

    var body: some View {
        ZStack {
            // Native frosted-glass vibrancy surface
            VisualEffectBlurView(
                material: .hudWindow,
                blendingMode: .behindWindow,
                state: .active
            )

            // Delicate inner glass sheen & top-left metric glow
            glassSheenOverlay

            // Primary card layout
            VStack(spacing: 0) {
                headerRow
                    .padding(.bottom, 7)

                middleMetricsRow
                    .padding(.bottom, 6)

                SparklineView(values: history, metric: metric)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .opacity(isArrangeMode ? 0.30 : 1.0)
                    .animation(.easeInOut(duration: 0.2), value: isArrangeMode)
            }
            .padding(.horizontal, 12)
            .padding(.top, 10)
            .padding(.bottom, 9)

            // Arrange Mode visual chrome & action bar
            if isArrangeMode {
                arrangeModeOverlay
                    .transition(.opacity.combined(with: .scale(scale: 0.98)))
            }
        }
        .frame(width: CardMetrics.width, height: CardMetrics.height)
        .clipShape(cardShape)
        .overlay {
            borderOverlay
        }
        .animation(.easeInOut(duration: 0.2), value: isArrangeMode)
        .onDisappear {
            copiedResetTask?.cancel()
            copiedResetTask = nil
        }
    }

    // MARK: - Glass Surface & Borders

    private var glassSheenOverlay: some View {
        ZStack {
            // Subtle top-light sheen across the frosted glass
            LinearGradient(
                colors: [
                    Color.white.opacity(0.11),
                    Color.white.opacity(0.02),
                    Color.black.opacity(0.06),
                ],
                startPoint: .top,
                endPoint: .bottom
            )

            // Faint radial metric glow anchored behind the ring
            RadialGradient(
                colors: [
                    metric.primaryAccentColor.opacity(isArrangeMode ? 0.16 : 0.09),
                    Color.clear,
                ],
                center: UnitPoint(x: 0.18, y: 0.35),
                startRadius: 4,
                endRadius: 110
            )
        }
        .allowsHitTesting(false)
    }

    @ViewBuilder
    private var borderOverlay: some View {
        if isArrangeMode {
            // Distinct luminous unlocked rim in Arrange Mode
            ZStack {
                cardShape
                    .strokeBorder(
                        LinearGradient(
                            colors: [
                                metric.primaryAccentColor.opacity(0.95),
                                metric.secondaryAccentColor.opacity(0.75),
                                Color.white.opacity(0.65),
                                metric.primaryAccentColor.opacity(0.85),
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ),
                        lineWidth: 1.5
                    )

                cardShape
                    .stroke(metric.primaryAccentColor.opacity(0.35), lineWidth: 3)
                    .blur(radius: 2)
            }
            .allowsHitTesting(false)
        } else {
            // Subtle top-light specular 1pt glass stroke
            cardShape
                .strokeBorder(
                    LinearGradient(
                        colors: [
                            Color.white.opacity(0.42),
                            Color.white.opacity(0.14),
                            Color.white.opacity(0.05),
                            Color.white.opacity(0.18),
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    lineWidth: 1.0
                )
                .allowsHitTesting(false)
        }
    }

    // MARK: - Header Row

    private var headerRow: some View {
        HStack(spacing: 6) {
            Image(systemName: metric.symbolName)
                .font(.system(size: 10.5, weight: .semibold))
                .foregroundStyle(metric.primaryAccentColor)

            Text(metric.title)
                .font(.system(size: 12, weight: .semibold, design: .rounded))
                .foregroundStyle(.primary)
                .lineLimit(1)

            Spacer(minLength: 4)

            if isArrangeMode {
                Image(systemName: "line.3.horizontal")
                    .font(.system(size: 9.5, weight: .semibold))
                    .foregroundStyle(metric.primaryAccentColor.opacity(0.9))
                    .help("Drag Card to reposition")
            }

            headerBadge
        }
        .frame(height: 18)
    }

    @ViewBuilder
    private var headerBadge: some View {
        switch metric {
        case .cpu:
            let cores = sample.cpu.coreCount
            let label = cores > 0 ? "\(cores) \(cores == 1 ? "core" : "cores")" : "CPU"
            statusPill(text: label, tint: metric.primaryAccentColor, isNeutral: true)

        case .memory:
            statusPill(
                text: sample.memory.pressure.label,
                tint: pressureTint(sample.memory.pressure),
                isNeutral: false
            )

        case .gpu:
            if sample.gpu.isAvailable {
                statusPill(text: "Active", tint: metric.primaryAccentColor, isNeutral: false)
            } else {
                statusPill(text: "N/A", tint: .secondary, isNeutral: true)
            }

        case .power:
            statusPill(
                text: sample.power.thermalLevel.label,
                tint: thermalTint(sample.power.thermalLevel),
                isNeutral: false
            )
        }
    }

    private func statusPill(text: String, tint: Color, isNeutral: Bool) -> some View {
        Text(text)
            .font(.system(size: 9.5, weight: .semibold, design: .rounded))
            .monospacedDigit()
            .foregroundStyle(isNeutral ? Color.primary.opacity(0.82) : tint)
            .padding(.horizontal, 6.5)
            .padding(.vertical, 2)
            .background(
                Capsule(style: .continuous)
                    .fill(isNeutral ? Color.primary.opacity(0.09) : tint.opacity(0.16))
            )
            .overlay(
                Capsule(style: .continuous)
                    .strokeBorder(
                        isNeutral ? Color.white.opacity(0.14) : tint.opacity(0.32),
                        lineWidth: 0.5
                    )
            )
            .lineLimit(1)
    }

    // MARK: - Middle Row (Ring + Tailored Metric Details)

    private var middleMetricsRow: some View {
        HStack(spacing: 11) {
            ringView

            VStack(alignment: .leading, spacing: 3) {
                primaryDetailLine
                secondaryDetailLine
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .frame(height: 52)
    }

    @ViewBuilder
    private var ringView: some View {
        switch metric {
        case .cpu:
            MetricRingView(
                progress: sample.cpu.totalUtilization,
                valueText: "\(Int(sample.cpu.totalPercent.rounded()))%",
                metric: .cpu
            )

        case .memory:
            MetricRingView(
                progress: sample.memory.utilization,
                valueText: "\(Int(sample.memory.percent.rounded()))%",
                metric: .memory
            )

        case .gpu:
            if sample.gpu.isAvailable {
                MetricRingView(
                    progress: sample.gpu.deviceUtilization,
                    valueText: "\(Int(sample.gpu.devicePercent.rounded()))%",
                    metric: .gpu
                )
            } else {
                MetricRingView(
                    progress: 0,
                    valueText: "N/A",
                    metric: .gpu,
                    isDimmed: true
                )
            }

        case .power:
            if let battery = sample.power.batteryPercent {
                MetricRingView(
                    progress: battery / 100.0,
                    valueText: "\(Int(battery.rounded()))%",
                    metric: .power
                )
            } else {
                let thermal = sample.power.thermalLevel
                MetricRingView(
                    progress: thermal.normalizedLevel,
                    valueText: Self.thermalRingLabel(thermal),
                    metric: .power
                )
            }
        }
    }

    @ViewBuilder
    private var primaryDetailLine: some View {
        switch metric {
        case .cpu:
            let userPct = Int(sample.cpu.userPercent.rounded())
            let sysPct = Int(sample.cpu.systemPercent.rounded())
            Text("User \(userPct)% · Sys \(sysPct)%")
                .font(.system(size: 11.5, weight: .medium, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(.primary.opacity(0.92))
                .lineLimit(1)
                .minimumScaleFactor(0.85)

        case .memory:
            Text("\(Self.formatOneDecimal(sample.memory.usedGB)) / \(Self.formatOneDecimal(sample.memory.totalGB)) GB")
                .font(.system(size: 11.5, weight: .medium, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(.primary.opacity(0.92))
                .lineLimit(1)
                .minimumScaleFactor(0.85)

        case .gpu:
            Text(gpuPrimarySubtitle(sample.gpu))
                .font(.system(size: 11.5, weight: .medium, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(sample.gpu.isAvailable ? Color.primary.opacity(0.92) : Color.secondary)
                .lineLimit(1)
                .minimumScaleFactor(0.85)

        case .power:
            HStack(spacing: 4) {
                Image(systemName: powerSourceSymbol(sample.power))
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(powerSourceTint(sample.power))

                Text(powerPrimarySubtitle(sample.power))
                    .font(.system(size: 11.5, weight: .medium, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(.primary.opacity(0.92))
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
            }
        }
    }

    @ViewBuilder
    private var secondaryDetailLine: some View {
        switch metric {
        case .cpu:
            let idlePct = Int((sample.cpu.idleUtilization * 100.0).rounded())
            Text("Idle \(idlePct)%")
                .font(.system(size: 10.5, weight: .regular, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(.secondary)
                .lineLimit(1)

        case .memory:
            Text(
                "Act \(Self.formatOneDecimal(sample.memory.activeGB)) · "
                    + "Wrd \(Self.formatOneDecimal(sample.memory.wiredGB)) · "
                    + "Cmp \(Self.formatOneDecimal(sample.memory.compressedGB)) GB"
            )
            .font(.system(size: 9.5, weight: .regular, design: .rounded))
            .monospacedDigit()
            .foregroundStyle(.secondary)
            .lineLimit(1)
            .minimumScaleFactor(0.75)

        case .gpu:
            if sample.gpu.isAvailable {
                let text = formattedGPUMemory(sample.gpu) ?? "IOAccelerator live"
                Text(text)
                    .font(.system(size: 10.5, weight: .regular, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            } else {
                Text("No GPU metrics exposed")
                    .font(.system(size: 10, weight: .regular, design: .rounded))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }

        case .power:
            Text(powerSecondarySubtitle(sample.power))
                .font(.system(size: 10.5, weight: .regular, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .minimumScaleFactor(0.85)
        }
    }

    // MARK: - Arrange Mode Overlay

    private var arrangeModeOverlay: some View {
        VStack(spacing: 0) {
            // Subtle top-center drag handle pill
            Capsule(style: .continuous)
                .fill(Color.white.opacity(0.45))
                .frame(width: 28, height: 3)
                .padding(.top, 4)

            Spacer(minLength: 0)

            // Compact bottom Arrange Mode toolbar
            HStack(spacing: 5) {
                coordinateBadge

                Spacer(minLength: 2)

                Button {
                    triggerCopyCoordinates()
                } label: {
                    Image(systemName: showCopiedFeedback ? "checkmark" : "doc.on.doc")
                        .font(.system(size: 9.5, weight: .semibold))
                        .foregroundStyle(showCopiedFeedback ? Color.green : Color.primary.opacity(0.9))
                        .frame(width: 22, height: 20)
                        .background(
                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                .fill(showCopiedFeedback ? Color.green.opacity(0.18) : Color.primary.opacity(0.11))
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
                        Text("Save")
                            .font(.system(size: 9.5, weight: .semibold, design: .rounded))
                    }
                    .foregroundStyle(.primary.opacity(0.92))
                    .padding(.horizontal, 6)
                    .frame(height: 20)
                    .background(
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .fill(Color.primary.opacity(0.11))
                    )
                }
                .buttonStyle(.plain)
                .help("Save current position as a reusable Spot")

                Menu {
                    if spots.isEmpty {
                        Text("No saved spots yet")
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
                        Text("Spots")
                            .font(.system(size: 9.5, weight: .semibold, design: .rounded))
                    }
                    .foregroundStyle(.primary.opacity(0.92))
                    .padding(.horizontal, 6)
                    .frame(height: 20)
                    .background(
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .fill(metric.primaryAccentColor.opacity(0.22))
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .strokeBorder(metric.primaryAccentColor.opacity(0.42), lineWidth: 0.5)
                    )
                }
                .menuStyle(.borderlessButton)
                .menuIndicator(.hidden)
                .fixedSize()
                .help("Snap this Card to a saved Spot")
            }
            .padding(.horizontal, 7)
            .padding(.vertical, 5)
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(.ultraThinMaterial)
                    .overlay(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .strokeBorder(Color.white.opacity(0.18), lineWidth: 0.5)
                    )
            )
            .padding(.horizontal, 9)
            .padding(.bottom, 8)
        }
    }

    private var coordinateBadge: some View {
        HStack(spacing: 3) {
            if showCopiedFeedback {
                Image(systemName: "checkmark.circle.fill")
                    .font(.system(size: 9, weight: .semibold))
                    .foregroundStyle(.green)
                Text("Copied")
                    .font(.system(size: 10, weight: .semibold, design: .rounded))
                    .foregroundStyle(.green)
            } else {
                Text(ScreenCoordinateConverter.formatCoordinates(screenPoint))
                    .font(.system(size: 10, weight: .semibold, design: .monospaced))
                    .monospacedDigit()
                    .foregroundStyle(.primary.opacity(0.95))
            }
        }
        .lineLimit(1)
        .minimumScaleFactor(0.8)
        .padding(.horizontal, 6)
        .frame(height: 20)
        .background(
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .fill(showCopiedFeedback ? Color.green.opacity(0.14) : Color.black.opacity(0.18))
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

    // MARK: - Formatting & Semantic Tints

    private func pressureTint(_ pressure: MemoryPressure) -> Color {
        switch pressure {
        case .nominal:
            Color(red: 0.22, green: 0.86, blue: 0.62)
        case .warning:
            Color(red: 1.00, green: 0.74, blue: 0.26)
        case .critical:
            Color(red: 1.00, green: 0.38, blue: 0.36)
        }
    }

    private func thermalTint(_ level: ThermalLevel) -> Color {
        switch level {
        case .nominal:
            Color(red: 0.22, green: 0.86, blue: 0.62)
        case .fair:
            Color(red: 1.00, green: 0.80, blue: 0.28)
        case .serious:
            Color(red: 1.00, green: 0.56, blue: 0.24)
        case .critical:
            Color(red: 1.00, green: 0.36, blue: 0.36)
        }
    }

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

    private func powerSourceTint(_ power: PowerThermalMetrics) -> Color {
        if power.isCharging {
            return Color(red: 0.28, green: 0.88, blue: 0.56)
        }
        if power.isExternalPowerConnected {
            return metric.primaryAccentColor
        }
        if let battery = power.batteryPercent, battery < 20 {
            return Color(red: 1.00, green: 0.38, blue: 0.36)
        }
        return Color.secondary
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
