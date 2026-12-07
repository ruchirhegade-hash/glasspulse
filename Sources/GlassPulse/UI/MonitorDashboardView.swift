import AppKit
import GlassPulseCore
import Observation
import SwiftUI

/// Top-level tabs hosted inside the unified GlassPulse application window.
enum MainWindowTab: String, CaseIterable, Identifiable, Hashable, Sendable {
    case monitor
    case settings

    var id: String { rawValue }

    var title: String {
        switch self {
        case .monitor:
            "Monitor"
        case .settings:
            "Settings"
        }
    }

    var symbolName: String {
        switch self {
        case .monitor:
            "waveform.path.ecg"
        case .settings:
            "slider.horizontal.3"
        }
    }
}

/// Observable presentation model backing the unified GlassPulse application window
/// (live Monitor Dashboard + embedded Settings tab).
@MainActor
@Observable
final class MainWindowViewModel {
    var selectedTab: MainWindowTab
    let settingsViewModel: SettingsViewModel
    var historyByMetric: [MetricKind: [Double]]
    var loadAverage: LoadAverage
    var processes: [ProcessSummary]
    var processSortKey: ProcessSortKey = .cpu
    var processFilter: String = ""

    @ObservationIgnored
    var onToggleAllDesktopCards: @MainActor () -> Void

    init(
        selectedTab: MainWindowTab = .monitor,
        settingsViewModel: SettingsViewModel,
        historyByMetric: [MetricKind: [Double]] = [:],
        loadAverage: LoadAverage = .zero,
        processes: [ProcessSummary] = [],
        onToggleAllDesktopCards: @escaping @MainActor () -> Void = {}
    ) {
        self.selectedTab = selectedTab
        self.settingsViewModel = settingsViewModel
        self.historyByMetric = historyByMetric
        self.loadAverage = loadAverage
        self.processes = processes
        self.onToggleAllDesktopCards = onToggleAllDesktopCards
    }

    var snapshot: SettingsSnapshot {
        settingsViewModel.snapshot
    }

    var hasAnyVisibleDesktopCard: Bool {
        MetricKind.allCases.contains { metric in
            snapshot.deck.cards[metric]?.isVisible ?? true
        }
    }

    var visibleDesktopCardCount: Int {
        MetricKind.allCases.filter { metric in
            snapshot.deck.cards[metric]?.isVisible ?? true
        }.count
    }
}

/// Unified native macOS GlassPulse dashboard view combining a live monochrome performance
/// monitor (CPU, Memory, GPU, Power & Temps charts + sortable Process List) with the full
/// embedded `SettingsView` in a single frosted-glass application window.
struct MonitorDashboardView: View {
    private static let posixLocale = Locale(identifier: "en_US_POSIX")
    private static let clockFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "HH:mm:ss"
        return formatter
    }()

    @Bindable var viewModel: MainWindowViewModel

    private var snapshot: SettingsSnapshot { viewModel.snapshot }
    private var sample: TelemetrySample { snapshot.sample }
    private var appearance: AppearanceSettings { snapshot.deck.appearance }
    private var palette: CardPalette { CardPalette(theme: appearance.colorTheme) }

    private var resolvedWindowOpacity: Double {
        AppearanceSettings.clampOpacity(appearance.windowOpacity)
    }

    /// Scales inner section card fills and borders smoothly with App Window Opacity,
    /// snapping cleanly to `0.0` at or below `AppearanceSettings.backdropHideThreshold`.
    private var surfaceBackdropOpacity: Double {
        resolvedWindowOpacity <= AppearanceSettings.backdropHideThreshold ? 0.0 : resolvedWindowOpacity
    }

    /// Stable dashboard gauge geometry preserving the Deck's selected `GaugeStyle` and `ColorTheme`.
    private var dashboardGaugeAppearance: AppearanceSettings {
        AppearanceSettings(
            colorTheme: appearance.colorTheme,
            showGraphs: appearance.showGraphs,
            showSecondaryStats: appearance.showSecondaryStats,
            gaugeStyle: appearance.gaugeStyle,
            backgroundOpacity: 1.0,
            numberScale: 1.0,
            gaugeScale: 1.0
        )
    }

    var body: some View {
        GeometryReader { proxy in
            let width = proxy.size.width

            VStack(spacing: 0) {
                topChromeBar(width: width)

                Divider()
                    .opacity(0.24 * surfaceBackdropOpacity)

                Group {
                    switch viewModel.selectedTab {
                    case .monitor:
                        monitorTabContent(width: width)
                    case .settings:
                        SettingsView(viewModel: viewModel.settingsViewModel)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .frame(width: width, height: proxy.size.height)
        }
        .frame(minWidth: 260, maxWidth: .infinity, minHeight: 380, maxHeight: .infinity)
    }

    // MARK: - Top Chrome Bar

    private func topChromeBar(width: CGFloat) -> some View {
        let isCompactChrome = width < 400
        let horizontalPadding: CGFloat = width < 320 ? 10 : 14

        return VStack(spacing: 8) {
            HStack(spacing: isCompactChrome ? 6 : 8) {
                tabSwitcher(isCompact: isCompactChrome)

                Spacer(minLength: 4)

                HStack(spacing: isCompactChrome ? 4 : 6) {
                    desktopCardsToggleButton(isCompact: isCompactChrome)
                    arrangeModeToggleButton(isCompact: isCompactChrome)
                }
            }

            HStack(spacing: 8) {
                if viewModel.selectedTab == .monitor {
                    monitorModeSwitcher
                } else if !isCompactChrome {
                    loadAveragePill
                }

                Spacer(minLength: 6)

                if viewModel.selectedTab == .monitor, !isCompactChrome {
                    loadAveragePill
                }

                TimelineView(.periodic(from: .now, by: 1.0)) { context in
                    liveClockPill(date: context.date)
                }
            }
        }
        .padding(.horizontal, horizontalPadding)
        .padding(.top, 8)
        .padding(.bottom, 10)
    }

    private func tabSwitcher(isCompact: Bool) -> some View {
        HStack(spacing: 2) {
            ForEach(MainWindowTab.allCases) { tab in
                let isSelected = viewModel.selectedTab == tab
                Button {
                    viewModel.selectedTab = tab
                } label: {
                    HStack(spacing: isCompact ? 4 : 5) {
                        Image(systemName: tab.symbolName)
                            .font(.system(size: isCompact ? 10 : 10.5, weight: .semibold))
                        Text(tab.title)
                            .font(.system(size: isCompact ? 11 : 11.5, weight: .semibold, design: .rounded))
                            .lineLimit(1)
                    }
                    .foregroundStyle(isSelected ? Color.black.opacity(0.92) : palette.secondaryForeground)
                    .padding(.horizontal, isCompact ? 8 : 10)
                    .padding(.vertical, 5)
                    .background(
                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                            .fill(isSelected ? Color.white.opacity(0.92) : Color.clear)
                    )
                }
                .buttonStyle(.plain)
            }
        }
        .padding(2.5)
        .background(
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .fill(Color.white.opacity(0.07 * surfaceBackdropOpacity))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .strokeBorder(Color.white.opacity(0.14 * surfaceBackdropOpacity), lineWidth: 1.0)
        )
    }

    private var monitorModeSwitcher: some View {
        let backdropOpacity = surfaceBackdropOpacity
        return HStack(spacing: 2) {
            ForEach(MonitorDisplayMode.allCases) { mode in
                monitorModeButton(for: mode)
            }
        }
        .padding(2)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(Color.white.opacity(0.06 * backdropOpacity))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .strokeBorder(Color.white.opacity(0.13 * backdropOpacity), lineWidth: 1.0)
        )
        .help("Switch between Full Monitor dashboard and compact Side Mode (⌘⇧M)")
    }

    private func monitorModeButton(for mode: MonitorDisplayMode) -> some View {
        let isSelected = appearance.monitorMode == mode
        let textColor: Color = isSelected ? Color.black.opacity(0.92) : palette.secondaryForeground
        let fillColor: Color = isSelected ? Color.white.opacity(0.92) : Color.clear

        return Button {
            viewModel.settingsViewModel.actions.onSetMonitorMode(mode)
        } label: {
            Text(mode.displayName)
                .font(.system(size: 10.5, weight: .semibold, design: .rounded))
                .lineLimit(1)
                .foregroundStyle(textColor)
                .padding(.horizontal, 9)
                .padding(.vertical, 4)
                .background(
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(fillColor)
                )
        }
        .buttonStyle(.plain)
    }

    private func desktopCardsToggleButton(isCompact: Bool) -> some View {
        let anyVisible = viewModel.hasAnyVisibleDesktopCard
        return Button {
            viewModel.onToggleAllDesktopCards()
        } label: {
            HStack(spacing: 5) {
                Image(systemName: anyVisible ? "square.grid.2x2.fill" : "square.grid.2x2")
                    .font(.system(size: 10.5, weight: .semibold))
                if !isCompact {
                    Text("Desktop Cards")
                        .font(.system(size: 11, weight: .semibold, design: .rounded))
                        .lineLimit(1)
                }
            }
            .foregroundStyle(anyVisible ? palette.foreground : palette.secondaryForeground)
            .padding(.horizontal, isCompact ? 7.5 : 9)
            .padding(.vertical, 5.5)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(
                        (anyVisible ? palette.controlAccentFill : Color.white.opacity(0.06))
                            .opacity(surfaceBackdropOpacity)
                    )
            )
            .overlay(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .strokeBorder(
                        (anyVisible ? palette.controlAccentBorder : Color.white.opacity(0.14))
                            .opacity(surfaceBackdropOpacity),
                        lineWidth: 1.0
                    )
            )
        }
        .buttonStyle(.plain)
        .help(anyVisible ? "Hide all 4 desktop Cards" : "Show all 4 desktop Cards")
    }

    private func arrangeModeToggleButton(isCompact: Bool) -> some View {
        let isArrangeActive = snapshot.isArrangeMode
        return Button {
            viewModel.settingsViewModel.actions.onToggleArrangeMode()
        } label: {
            HStack(spacing: 4.5) {
                Image(
                    systemName: isArrangeActive
                        ? "checkmark.circle.fill"
                        : "arrow.up.and.down.and.arrow.left.and.right"
                )
                .font(.system(size: 10.5, weight: .semibold))

                if !isCompact {
                    Text("Arrange")
                        .font(.system(size: 11, weight: .semibold, design: .rounded))
                        .lineLimit(1)
                }
            }
            .foregroundStyle(isArrangeActive ? Color.black.opacity(0.92) : palette.secondaryForeground)
            .padding(.horizontal, isCompact ? 7.5 : 9)
            .padding(.vertical, 5.5)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(
                        isArrangeActive
                            ? Color.white.opacity(0.92)
                            : Color.white.opacity(0.06 * surfaceBackdropOpacity)
                    )
            )
            .overlay(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .strokeBorder(
                        isArrangeActive
                            ? Color.white.opacity(0.95)
                            : Color.white.opacity(0.14 * surfaceBackdropOpacity),
                        lineWidth: 1.0
                    )
            )
        }
        .buttonStyle(.plain)
        .help(isArrangeActive ? "Finish Arrange Mode (Esc)" : "Toggle Arrange Mode (⌘⇧A)")
    }

    private var loadAveragePill: some View {
        let load = viewModel.loadAverage
        let formattedLoad = String(
            format: "%.2f · %.2f · %.2f",
            locale: Self.posixLocale,
            load.oneMinute,
            load.fiveMinutes,
            load.fifteenMinutes
        )

        return HStack(spacing: 6) {
            Text("LOAD")
                .font(.system(size: 9.5, weight: .semibold, design: .rounded))
                .tracking(0.5)
                .foregroundStyle(palette.tertiaryForeground)

            Text(formattedLoad)
                .font(.system(size: 11, weight: .medium, design: .monospaced))
                .monospacedDigit()
                .foregroundStyle(palette.foreground)
                .lineLimit(1)
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 4)
        .background(
            Capsule(style: .continuous)
                .fill(Color.white.opacity(0.055 * surfaceBackdropOpacity))
        )
        .overlay(
            Capsule(style: .continuous)
                .strokeBorder(Color.white.opacity(0.12 * surfaceBackdropOpacity), lineWidth: 1.0)
        )
    }

    private func liveClockPill(date: Date) -> some View {
        HStack(spacing: 5) {
            Circle()
                .fill(palette.isMonochrome ? Color.white.opacity(0.75) : palette.accent)
                .frame(width: 5, height: 5)

            Text(Self.clockFormatter.string(from: date))
                .font(.system(size: 11, weight: .medium, design: .monospaced))
                .monospacedDigit()
                .foregroundStyle(palette.secondaryForeground)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background(
            Capsule(style: .continuous)
                .fill(Color.white.opacity(0.055 * surfaceBackdropOpacity))
        )
        .overlay(
            Capsule(style: .continuous)
                .strokeBorder(Color.white.opacity(0.12 * surfaceBackdropOpacity), lineWidth: 1.0)
        )
    }

    // MARK: - Monitor Tab

    @ViewBuilder
    private func monitorTabContent(width: CGFloat) -> some View {
        switch appearance.monitorMode {
        case .full:
            fullMonitorContent(width: width)
        case .side:
            sideMonitorContent(width: width)
        }
    }

    private func fullMonitorContent(width: CGFloat) -> some View {
        let isWideLayout = width >= 640
        let isNarrowLayout = width < 480
        let horizontalPadding: CGFloat = width < 320 ? 10 : 14

        return ScrollView(.vertical) {
            VStack(alignment: .leading, spacing: 12) {
                cpuHeroSection(isNarrow: isNarrowLayout)

                if isWideLayout {
                    HStack(alignment: .top, spacing: 12) {
                        memorySection
                            .frame(maxWidth: .infinity)
                        gpuSection
                            .frame(maxWidth: .infinity)
                    }
                    powerSection
                } else {
                    memorySection
                    gpuSection
                    powerSection
                }

                processListSection(isNarrow: isNarrowLayout)
            }
            .padding(.horizontal, horizontalPadding)
            .padding(.vertical, 12)
        }
    }

    // MARK: - Side Mode (Vertical Percentages Stack + #1 Top Process)

    private func sideMonitorContent(width: CGFloat) -> some View {
        let isCompact = width < 320
        let horizontalPadding: CGFloat = isCompact ? 10 : 14
        let verticalPadding: CGFloat = 12
        let stackSpacing: CGFloat = isCompact ? 8 : 10

        return GeometryReader { sideProxy in
            let usableHeight = max(sideProxy.size.height - verticalPadding * 2 - stackSpacing * 4, 220)
            let rowHeight = usableHeight / 5.0

            VStack(alignment: .leading, spacing: stackSpacing) {
                ForEach(MetricKind.allCases) { metric in
                    sideMetricRow(for: metric, isCompact: isCompact, rowHeight: rowHeight)
                }

                sideTopProcessSection(isCompact: isCompact, rowHeight: rowHeight)
            }
            .padding(.horizontal, horizontalPadding)
            .padding(.vertical, verticalPadding)
            .frame(width: sideProxy.size.width, height: sideProxy.size.height, alignment: .topLeading)
        }
    }

    private func sideMetricRow(for metric: MetricKind, isCompact: Bool, rowHeight: CGFloat) -> some View {
        let readout = sideMetricReadout(for: metric)
        let heightDrivenBase = min(max(rowHeight * 0.42, isCompact ? 22 : 26), 64)
        let scale = CGFloat(AppearanceSettings.clampScale(appearance.numberScale))
        let maxFontForRow = max(20, rowHeight - (isCompact ? 20 : 26))
        let resolvedFontSize = min(max(heightDrivenBase * scale, 18), min(84, maxFontForRow))
        let labelFontSize = min(max(rowHeight * 0.14, isCompact ? 12 : 13), 18)
        let iconFontSize = min(max(rowHeight * 0.13, isCompact ? 11.5 : 12.5), 17)
        let valueColor: Color = if readout.isDimmed {
            palette.secondaryForeground
        } else {
            palette.isMonochrome ? palette.foreground : palette.accent
        }

        return dashboardSection(padding: isCompact ? 10 : 14, fillHeight: true) {
            HStack(alignment: .center, spacing: 8) {
                HStack(spacing: 7) {
                    Image(systemName: metric.symbolName)
                        .font(.system(size: iconFontSize, weight: .semibold))
                        .foregroundStyle(palette.accent)
                        .frame(width: 18, alignment: .center)

                    Text(Self.sideMetricTitle(for: metric))
                        .font(.system(size: labelFontSize, weight: .semibold, design: .rounded))
                        .foregroundStyle(palette.secondaryForeground)
                        .lineLimit(1)
                }

                Spacer(minLength: 8)

                Text(readout.valueText)
                    .font(.system(size: resolvedFontSize, weight: .semibold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(valueColor)
                    .lineLimit(1)
                    .minimumScaleFactor(0.55)
                    .contentTransition(.numericText())
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        }
    }

    private func sideMetricReadout(for metric: MetricKind) -> (valueText: String, isDimmed: Bool) {
        guard snapshot.hasReceivedLiveSample else {
            return ("--%", true)
        }

        switch metric {
        case .cpu:
            return ("\(Int(sample.cpu.totalPercent.rounded()))%", false)
        case .memory:
            return ("\(Int(sample.memory.percent.rounded()))%", false)
        case .gpu:
            if sample.gpu.isAvailable {
                return ("\(Int(sample.gpu.devicePercent.rounded()))%", false)
            }
            return ("N/A", true)
        case .power:
            if let battery = sample.power.batteryPercent {
                return ("\(Int(battery.rounded()))%", false)
            }
            return (Self.thermalShortLabel(sample.power.thermalLevel), false)
        }
    }

    private static func sideMetricTitle(for metric: MetricKind) -> String {
        switch metric {
        case .cpu:
            "CPU"
        case .memory:
            "Memory"
        case .gpu:
            "GPU"
        case .power:
            "Power"
        }
    }

    private func sideTopProcessSection(isCompact: Bool, rowHeight: CGFloat) -> some View {
        let topProcess = ProcessListParser.filterAndSort(
            viewModel.processes,
            sortBy: viewModel.processSortKey,
            filter: "",
            limit: 1
        ).first
        let processNameSize = min(max(rowHeight * 0.145, isCompact ? 12 : 13), 18)
        let statsSize = min(max(rowHeight * 0.115, 11), 14)

        return dashboardSection(padding: isCompact ? 10 : 14, fillHeight: true) {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 6) {
                    Image(systemName: "list.bullet.rectangle.portrait")
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundStyle(palette.accent)

                    Text("Top Process")
                        .font(.system(size: isCompact ? 11.5 : 12.5, weight: .semibold, design: .rounded))
                        .foregroundStyle(palette.secondaryForeground)
                        .lineLimit(1)

                    Spacer(minLength: 4)

                    sideProcessSortControl
                }

                Spacer(minLength: 0)

                if let topProcess {
                    let formattedCPU = String(format: "%.1f%%", locale: Self.posixLocale, topProcess.cpuPercent)

                    VStack(alignment: .leading, spacing: 6) {
                        HStack(spacing: 6) {
                            RoundedRectangle(cornerRadius: 1.5, style: .continuous)
                                .fill(palette.isMonochrome ? Color.white.opacity(0.85) : palette.accent)
                                .frame(width: 2.5, height: max(12, processNameSize * 0.9))

                            Text(topProcess.name)
                                .font(.system(size: processNameSize, weight: .semibold, design: .monospaced))
                                .foregroundStyle(palette.foreground)
                                .lineLimit(1)
                                .truncationMode(.tail)
                        }

                        HStack(spacing: 6) {
                            Text("CPU \(formattedCPU)")
                                .foregroundStyle(
                                    viewModel.processSortKey == .cpu
                                        ? palette.foreground
                                        : palette.secondaryForeground
                                )
                                .fontWeight(viewModel.processSortKey == .cpu ? .semibold : .regular)

                            Text("·")
                                .foregroundStyle(palette.tertiaryForeground)

                            Text(topProcess.formattedMemory)
                                .foregroundStyle(
                                    viewModel.processSortKey == .memory
                                        ? palette.foreground
                                        : palette.secondaryForeground
                                )
                                .fontWeight(viewModel.processSortKey == .memory ? .semibold : .regular)

                            Text("·")
                                .foregroundStyle(palette.tertiaryForeground)

                            Text("\(topProcess.instanceCount)×")
                                .foregroundStyle(palette.tertiaryForeground)
                                .accessibilityLabel("\(topProcess.instanceCount) instances")

                            Spacer(minLength: 0)
                        }
                        .font(.system(size: statsSize, design: .monospaced))
                        .monospacedDigit()
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                    }
                } else {
                    Text("Sampling processes…")
                        .font(.system(size: 11, weight: .regular, design: .rounded))
                        .foregroundStyle(palette.secondaryForeground)
                }

                Spacer(minLength: 0)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        }
    }

    private var sideProcessSortControl: some View {
        let backdropOpacity = surfaceBackdropOpacity
        return HStack(spacing: 2) {
            ForEach(ProcessSortKey.allCases) { key in
                sideProcessSortButton(for: key)
            }
        }
        .padding(2)
        .background(
            RoundedRectangle(cornerRadius: 6.5, style: .continuous)
                .fill(Color.white.opacity(0.06 * backdropOpacity))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 6.5, style: .continuous)
                .strokeBorder(Color.white.opacity(0.13 * backdropOpacity), lineWidth: 1.0)
        )
    }

    private func sideProcessSortButton(for key: ProcessSortKey) -> some View {
        let isSelected = viewModel.processSortKey == key
        let shortLabel = key == .cpu ? "CPU" : "Mem"
        let textColor: Color = isSelected ? Color.black.opacity(0.92) : palette.secondaryForeground
        let fillColor: Color = isSelected ? Color.white.opacity(0.90) : Color.clear

        return Button {
            viewModel.processSortKey = key
        } label: {
            Text(shortLabel)
                .font(.system(size: 9.5, weight: .semibold, design: .rounded))
                .foregroundStyle(textColor)
                .padding(.horizontal, 6.5)
                .padding(.vertical, 3)
                .background(
                    RoundedRectangle(cornerRadius: 4.5, style: .continuous)
                        .fill(fillColor)
                )
        }
        .buttonStyle(.plain)
    }

    // MARK: - CPU Hero Section

    private func cpuHeroSection(isNarrow: Bool) -> some View {
        let cpu = sample.cpu
        let cpuText = snapshot.hasReceivedLiveSample ? "\(Int(cpu.totalPercent.rounded()))%" : "--%"
        let userPct = Int(cpu.userPercent.rounded())
        let sysPct = Int(cpu.systemPercent.rounded())
        let idlePct = Int((cpu.idleUtilization * 100.0).rounded())
        let coreText = cpu.coreCount > 0 ? "\(cpu.coreCount) \(cpu.coreCount == 1 ? "core" : "cores")" : "CPU"
        let gaugeGeometry = CardVisualGeometry.solve(
            for: CardSize(width: 260, height: 152),
            appearance: dashboardGaugeAppearance
        )

        return dashboardSection {
            VStack(alignment: .leading, spacing: 10) {
                // Header
                HStack(alignment: .center, spacing: 7) {
                    Image(systemName: MetricKind.cpu.symbolName)
                        .font(.system(size: 12.5, weight: .semibold))
                        .foregroundStyle(palette.accent)

                    Text("CPU Usage")
                        .font(.system(size: 13.5, weight: .semibold, design: .rounded))
                        .foregroundStyle(palette.foreground)

                    if appearance.showSecondaryStats {
                        sectionBadge(coreText, isMuted: false)
                    }

                    Spacer(minLength: 6)

                    if appearance.showSecondaryStats, !isNarrow {
                        Text("User \(userPct)% · Sys \(sysPct)% · Idle \(idlePct)%")
                            .font(.system(size: 11, weight: .medium, design: .monospaced))
                            .monospacedDigit()
                            .foregroundStyle(palette.secondaryForeground)
                            .lineLimit(1)
                    }
                }

                // Primary Gauge & Breakdown Row
                cpuGaugeRow(
                    progress: cpu.totalUtilization,
                    valueText: cpuText,
                    breakdownText: "User \(userPct)% · Sys \(sysPct)% · Idle \(idlePct)%",
                    showInlineBreakdown: appearance.showSecondaryStats && isNarrow,
                    geometry: gaugeGeometry
                )

                // Tall 60-sample live CPU chart
                if appearance.showGraphs {
                    DashboardChartView(
                        values: viewModel.historyByMetric[.cpu] ?? [],
                        palette: palette,
                        topLabel: "100%",
                        midLabel: "50%",
                        bottomLabel: "0%",
                        surfaceBackdropOpacity: surfaceBackdropOpacity
                    )
                    .frame(height: 112)
                }
            }
        }
    }

    @ViewBuilder
    private func cpuGaugeRow(
        progress: Double,
        valueText: String,
        breakdownText: String,
        showInlineBreakdown: Bool,
        geometry: CardVisualGeometry
    ) -> some View {
        switch appearance.gaugeStyle {
        case .ring, .arc:
            HStack(spacing: 14) {
                MetricGaugeView(
                    style: appearance.gaugeStyle,
                    progress: progress,
                    valueText: valueText,
                    palette: palette,
                    geometry: geometry,
                    isCompact: false,
                    isDimmed: !snapshot.hasReceivedLiveSample
                )

                if appearance.showSecondaryStats {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(breakdownText)
                            .font(.system(size: 11.5, weight: .medium, design: .monospaced))
                            .monospacedDigit()
                            .foregroundStyle(palette.foreground)
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)

                        Text("60-second rolling utilization")
                            .font(.system(size: 10.5, weight: .regular, design: .rounded))
                            .foregroundStyle(palette.tertiaryForeground)
                            .lineLimit(1)
                    }
                }

                Spacer(minLength: 0)
            }

        case .bar, .segmented:
            MetricGaugeView(
                style: appearance.gaugeStyle,
                progress: progress,
                valueText: valueText,
                palette: palette,
                geometry: geometry,
                isCompact: false,
                isDimmed: !snapshot.hasReceivedLiveSample
            ) {
                if showInlineBreakdown {
                    Text(breakdownText)
                        .font(.system(size: 10.5, weight: .medium, design: .monospaced))
                        .monospacedDigit()
                        .foregroundStyle(palette.secondaryForeground)
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                }
            }

        case .numberOnly:
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                MetricGaugeView(
                    style: .numberOnly,
                    progress: progress,
                    valueText: valueText,
                    palette: palette,
                    geometry: geometry,
                    isCompact: false,
                    isDimmed: !snapshot.hasReceivedLiveSample
                )

                if showInlineBreakdown {
                    Text(breakdownText)
                        .font(.system(size: 11, weight: .medium, design: .monospaced))
                        .monospacedDigit()
                        .foregroundStyle(palette.secondaryForeground)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                }

                Spacer(minLength: 0)
            }
        }
    }

    // MARK: - Memory Section

    private var memorySection: some View {
        let memory = sample.memory
        let valueText = snapshot.hasReceivedLiveSample ? "\(Int(memory.percent.rounded()))%" : "--%"
        let usedLine = "\(Self.formatOneDecimal(memory.usedGB)) / \(Self.formatOneDecimal(memory.totalGB)) GB"
        let breakdownLine = "Act \(Self.formatOneDecimal(memory.activeGB)) · "
            + "Wrd \(Self.formatOneDecimal(memory.wiredGB)) · "
            + "Cmp \(Self.formatOneDecimal(memory.compressedGB)) GB"

        return metricDetailSection(
            metric: .memory,
            title: "Memory Usage",
            badgeText: appearance.showSecondaryStats ? memory.pressure.label : nil,
            badgeMuted: false,
            progress: memory.utilization,
            valueText: valueText,
            isDimmed: !snapshot.hasReceivedLiveSample,
            primaryDetail: usedLine,
            secondaryDetail: breakdownLine,
            history: viewModel.historyByMetric[.memory] ?? [],
            chartTopLabel: "100%",
            chartMidLabel: "50%",
            chartBottomLabel: "0%"
        )
    }

    // MARK: - GPU Section

    private var gpuSection: some View {
        let gpu = sample.gpu
        let isAvailable = snapshot.hasReceivedLiveSample && gpu.isAvailable
        let valueText: String = if !snapshot.hasReceivedLiveSample {
            "--%"
        } else if gpu.isAvailable {
            "\(Int(gpu.devicePercent.rounded()))%"
        } else {
            "N/A"
        }

        let primaryDetail = Self.gpuPrimarySubtitle(gpu, hasSample: snapshot.hasReceivedLiveSample)
        let secondaryDetail: String = if !snapshot.hasReceivedLiveSample {
            "Sampling IOAccelerator…"
        } else if gpu.isAvailable {
            Self.formattedGPUMemory(gpu) ?? "IOAccelerator live"
        } else {
            "No GPU metrics exposed"
        }

        return metricDetailSection(
            metric: .gpu,
            title: "GPU",
            badgeText: appearance.showSecondaryStats ? (gpu.isAvailable ? "Active" : "N/A") : nil,
            badgeMuted: !gpu.isAvailable,
            progress: isAvailable ? gpu.deviceUtilization : 0,
            valueText: valueText,
            isDimmed: !isAvailable,
            primaryDetail: primaryDetail,
            secondaryDetail: secondaryDetail,
            history: viewModel.historyByMetric[.gpu] ?? [],
            chartTopLabel: "100%",
            chartMidLabel: "50%",
            chartBottomLabel: "0%"
        )
    }

    // MARK: - Power & Temps Section

    private var powerSection: some View {
        let power = sample.power
        let progress: Double
        let valueText: String
        if let battery = power.batteryPercent {
            progress = battery / 100.0
            valueText = "\(Int(battery.rounded()))%"
        } else {
            progress = power.thermalLevel.normalizedLevel
            valueText = Self.thermalShortLabel(power.thermalLevel)
        }

        let primaryDetail = Self.powerPrimarySubtitle(power)
        let secondaryDetail = Self.powerSecondarySubtitle(power)
        let showsWattScale = power.systemPowerWatts != nil

        return metricDetailSection(
            metric: .power,
            title: "Power & Temps",
            badgeText: appearance.showSecondaryStats ? power.thermalLevel.label : nil,
            badgeMuted: false,
            progress: progress,
            valueText: valueText,
            isDimmed: !snapshot.hasReceivedLiveSample,
            primaryDetail: primaryDetail,
            secondaryDetail: secondaryDetail,
            primarySymbol: Self.powerSourceSymbol(power),
            history: viewModel.historyByMetric[.power] ?? [],
            chartTopLabel: showsWattScale ? "60W" : "100%",
            chartMidLabel: showsWattScale ? "30W" : "50%",
            chartBottomLabel: showsWattScale ? "0W" : "0%"
        )
    }

    // MARK: - Shared Metric Detail Section Builder

    private func metricDetailSection(
        metric: MetricKind,
        title: String,
        badgeText: String?,
        badgeMuted: Bool,
        progress: Double,
        valueText: String,
        isDimmed: Bool,
        primaryDetail: String,
        secondaryDetail: String,
        primarySymbol: String? = nil,
        history: [Double],
        chartTopLabel: String,
        chartMidLabel: String,
        chartBottomLabel: String
    ) -> some View {
        let gaugeGeometry = CardVisualGeometry.solve(
            for: CardSize(width: 240, height: 144),
            appearance: dashboardGaugeAppearance
        )

        return dashboardSection {
            VStack(alignment: .leading, spacing: 9) {
                // Header
                HStack(spacing: 6) {
                    Image(systemName: metric.symbolName)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(palette.accent)

                    Text(title)
                        .font(.system(size: 13, weight: .semibold, design: .rounded))
                        .foregroundStyle(palette.foreground)
                        .lineLimit(1)

                    Spacer(minLength: 4)

                    if let badgeText {
                        sectionBadge(badgeText, isMuted: badgeMuted)
                    }
                }

                // Gauge + Secondary Details
                metricGaugeBody(
                    progress: progress,
                    valueText: valueText,
                    isDimmed: isDimmed,
                    primaryDetail: primaryDetail,
                    secondaryDetail: secondaryDetail,
                    primarySymbol: primarySymbol,
                    geometry: gaugeGeometry
                )

                // Live 60-sample chart
                if appearance.showGraphs {
                    DashboardChartView(
                        values: history,
                        palette: palette,
                        topLabel: chartTopLabel,
                        midLabel: chartMidLabel,
                        bottomLabel: chartBottomLabel,
                        surfaceBackdropOpacity: surfaceBackdropOpacity
                    )
                    .frame(height: 68)
                }
            }
        }
    }

    @ViewBuilder
    private func metricGaugeBody(
        progress: Double,
        valueText: String,
        isDimmed: Bool,
        primaryDetail: String,
        secondaryDetail: String,
        primarySymbol: String?,
        geometry: CardVisualGeometry
    ) -> some View {
        switch appearance.gaugeStyle {
        case .ring, .arc, .numberOnly:
            HStack(spacing: 12) {
                MetricGaugeView(
                    style: appearance.gaugeStyle,
                    progress: progress,
                    valueText: valueText,
                    palette: palette,
                    geometry: geometry,
                    isCompact: false,
                    isDimmed: isDimmed
                )

                if appearance.showSecondaryStats {
                    detailLines(
                        primary: primaryDetail,
                        secondary: secondaryDetail,
                        primarySymbol: primarySymbol,
                        alignment: .leading
                    )
                    .frame(maxWidth: .infinity, alignment: .leading)
                } else {
                    Spacer(minLength: 0)
                }
            }

        case .bar, .segmented:
            MetricGaugeView(
                style: appearance.gaugeStyle,
                progress: progress,
                valueText: valueText,
                palette: palette,
                geometry: geometry,
                isCompact: false,
                isDimmed: isDimmed
            ) {
                if appearance.showSecondaryStats {
                    detailLines(
                        primary: primaryDetail,
                        secondary: secondaryDetail,
                        primarySymbol: primarySymbol,
                        alignment: .trailing
                    )
                }
            }
        }
    }

    private func detailLines(
        primary: String,
        secondary: String,
        primarySymbol: String?,
        alignment: HorizontalAlignment
    ) -> some View {
        VStack(alignment: alignment, spacing: 2.5) {
            HStack(spacing: 4) {
                if let primarySymbol {
                    Image(systemName: primarySymbol)
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(palette.accent)
                }
                Text(primary)
                    .font(.system(size: 11.5, weight: .medium, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(palette.foreground)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
            }

            Text(secondary)
                .font(.system(size: 10.5, weight: .regular, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(palette.secondaryForeground)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
        }
    }

    // MARK: - Live Process List Section

    private func processListSection(isNarrow: Bool) -> some View {
        let displayedProcesses = ProcessListParser.filterAndSort(
            viewModel.processes,
            sortBy: viewModel.processSortKey,
            filter: viewModel.processFilter,
            limit: 30
        )

        let maxSortMetric: Double = switch viewModel.processSortKey {
        case .cpu:
            max(displayedProcesses.first?.cpuPercent ?? 0, 1.0)
        case .memory:
            max(Double(displayedProcesses.first?.memoryBytes ?? 0), 1.0)
        }

        return dashboardSection {
            VStack(alignment: .leading, spacing: 9) {
                // Header & Controls
                if isNarrow {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack(spacing: 8) {
                            processListTitle(count: displayedProcesses.count)
                            Spacer(minLength: 6)
                            processSortControl
                        }
                        processFilterField
                    }
                } else {
                    HStack(spacing: 8) {
                        processListTitle(count: displayedProcesses.count)
                        Spacer(minLength: 6)
                        processFilterField
                            .frame(maxWidth: 190)
                        processSortControl
                    }
                }

                // Monospaced Table Header
                HStack(spacing: 8) {
                    Text("COMMAND")
                        .frame(maxWidth: .infinity, alignment: .leading)
                    Text("CPU %")
                        .frame(width: 60, alignment: .trailing)
                    Text("MEMORY")
                        .frame(width: 70, alignment: .trailing)
                    Text("COUNT")
                        .frame(width: 44, alignment: .trailing)
                }
                .font(.system(size: 9.5, weight: .semibold, design: .monospaced))
                .tracking(0.4)
                .foregroundStyle(palette.tertiaryForeground)
                .padding(.horizontal, 8)
                .padding(.top, 2)

                Divider()
                    .opacity(0.22)

                // Process Rows
                if viewModel.processes.isEmpty {
                    Text("Sampling running processes…")
                        .font(.system(size: 11.5, weight: .regular, design: .rounded))
                        .foregroundStyle(palette.secondaryForeground)
                        .frame(maxWidth: .infinity, alignment: .center)
                        .padding(.vertical, 18)
                } else if displayedProcesses.isEmpty {
                    Text("No processes matching \"\(viewModel.processFilter)\"")
                        .font(.system(size: 11.5, weight: .regular, design: .rounded))
                        .foregroundStyle(palette.secondaryForeground)
                        .frame(maxWidth: .infinity, alignment: .center)
                        .padding(.vertical, 18)
                } else {
                    LazyVStack(spacing: 2) {
                        ForEach(Array(displayedProcesses.enumerated()), id: \.element.id) { index, process in
                            processRow(
                                process,
                                index: index,
                                maxSortMetric: maxSortMetric
                            )
                        }
                    }
                }
            }
        }
    }

    private func processListTitle(count: Int) -> some View {
        HStack(spacing: 6) {
            Image(systemName: "list.bullet.rectangle.portrait")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(palette.accent)

            Text("Processes")
                .font(.system(size: 13, weight: .semibold, design: .rounded))
                .foregroundStyle(palette.foreground)

            if !viewModel.processes.isEmpty {
                sectionBadge("\(count)", isMuted: true)
            }
        }
    }

    private var processFilterField: some View {
        HStack(spacing: 5) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(palette.tertiaryForeground)

            TextField(
                "",
                text: $viewModel.processFilter,
                prompt: Text("Filter processes…")
                    .foregroundStyle(palette.tertiaryForeground)
            )
            .textFieldStyle(.plain)
            .font(.system(size: 11, weight: .regular, design: .rounded))
            .foregroundStyle(palette.foreground)

            if !viewModel.processFilter.isEmpty {
                Button {
                    viewModel.processFilter = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 10.5, weight: .medium))
                        .foregroundStyle(palette.tertiaryForeground)
                }
                .buttonStyle(.plain)
                .help("Clear process filter")
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 4.5)
        .background(
            RoundedRectangle(cornerRadius: 7, style: .continuous)
                .fill(Color.white.opacity(0.06))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 7, style: .continuous)
                .strokeBorder(Color.white.opacity(0.13), lineWidth: 1.0)
        )
    }

    private var processSortControl: some View {
        HStack(spacing: 2) {
            ForEach(ProcessSortKey.allCases) { key in
                let isSelected = viewModel.processSortKey == key
                Button {
                    viewModel.processSortKey = key
                } label: {
                    Text(key.displayName)
                        .font(.system(size: 10.5, weight: .semibold, design: .rounded))
                        .foregroundStyle(isSelected ? Color.black.opacity(0.92) : palette.secondaryForeground)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(
                            RoundedRectangle(cornerRadius: 5.5, style: .continuous)
                                .fill(isSelected ? Color.white.opacity(0.90) : Color.clear)
                        )
                }
                .buttonStyle(.plain)
            }
        }
        .padding(2)
        .background(
            RoundedRectangle(cornerRadius: 7.5, style: .continuous)
                .fill(Color.white.opacity(0.06))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 7.5, style: .continuous)
                .strokeBorder(Color.white.opacity(0.13), lineWidth: 1.0)
        )
    }

    private func processRow(
        _ process: ProcessSummary,
        index: Int,
        maxSortMetric: Double
    ) -> some View {
        let metricValue: Double = switch viewModel.processSortKey {
        case .cpu:
            process.cpuPercent
        case .memory:
            Double(process.memoryBytes)
        }
        let barFraction = min(max(metricValue / maxSortMetric, 0.0), 1.0)
        let isTopProcess = index == 0 && metricValue > 0
        let barColor: Color = if palette.isMonochrome {
            Color.white.opacity(isTopProcess ? 0.13 : 0.065)
        } else {
            palette.accent.opacity(isTopProcess ? 0.22 : 0.11)
        }
        let zebraColor = index.isMultiple(of: 2) ? Color.white.opacity(0.028) : Color.clear
        let formattedCPU = String(format: "%.1f%%", locale: Self.posixLocale, process.cpuPercent)

        return ZStack(alignment: .leading) {
            // Subtle zebra row tint
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .fill(zebraColor)

            // Flat proportional utilization bar (zero glow)
            GeometryReader { proxy in
                if barFraction > 0.01 {
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(barColor)
                        .frame(width: max(4, proxy.size.width * CGFloat(barFraction)))
                }
            }

            HStack(spacing: 8) {
                HStack(spacing: 5) {
                    if isTopProcess {
                        RoundedRectangle(cornerRadius: 1.5, style: .continuous)
                            .fill(palette.isMonochrome ? Color.white.opacity(0.85) : palette.accent)
                            .frame(width: 2.5, height: 11)
                    }

                    Text(process.name)
                        .font(.system(size: 11.5, weight: isTopProcess ? .semibold : .regular, design: .monospaced))
                        .foregroundStyle(isTopProcess ? palette.foreground : palette.foreground.opacity(0.90))
                        .lineLimit(1)
                        .truncationMode(.tail)
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                Text(formattedCPU)
                    .font(.system(size: 11, weight: viewModel.processSortKey == .cpu ? .semibold : .regular, design: .monospaced))
                    .monospacedDigit()
                    .foregroundStyle(
                        viewModel.processSortKey == .cpu
                            ? palette.foreground
                            : palette.secondaryForeground
                    )
                    .frame(width: 60, alignment: .trailing)

                Text(process.formattedMemory)
                    .font(.system(size: 11, weight: viewModel.processSortKey == .memory ? .semibold : .regular, design: .monospaced))
                    .monospacedDigit()
                    .foregroundStyle(
                        viewModel.processSortKey == .memory
                            ? palette.foreground
                            : palette.secondaryForeground
                    )
                    .frame(width: 70, alignment: .trailing)

                Text("\(process.instanceCount)")
                    .font(.system(size: 10.5, weight: .regular, design: .monospaced))
                    .monospacedDigit()
                    .foregroundStyle(
                        process.instanceCount > 1
                            ? palette.secondaryForeground
                            : palette.tertiaryForeground
                    )
                    .frame(width: 44, alignment: .trailing)
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 5.5)
        }
    }

    // MARK: - Shared Section Chrome

    private func dashboardSection<Content: View>(
        padding: CGFloat = 12,
        fillHeight: Bool = false,
        @ViewBuilder content: () -> Content
    ) -> some View {
        content()
            .padding(padding)
            .frame(maxWidth: .infinity, maxHeight: fillHeight ? .infinity : nil, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(Color.white.opacity(0.05 * surfaceBackdropOpacity))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(
                        (palette.isMonochrome ? Color.white.opacity(0.14) : palette.border)
                            .opacity(surfaceBackdropOpacity),
                        lineWidth: 1.0
                    )
            )
    }

    private func sectionBadge(_ text: String, isMuted: Bool) -> some View {
        Text(text)
            .font(.system(size: 10, weight: .semibold, design: .rounded))
            .monospacedDigit()
            .foregroundStyle(isMuted ? palette.secondaryForeground : palette.badgeForeground)
            .padding(.horizontal, 7)
            .padding(.vertical, 2)
            .background(
                Capsule(style: .continuous)
                    .fill(isMuted ? Color.white.opacity(0.07) : palette.badgeFill)
            )
            .overlay(
                Capsule(style: .continuous)
                    .strokeBorder(
                        isMuted ? Color.white.opacity(0.13) : palette.badgeBorder,
                        lineWidth: 0.75
                    )
            )
            .lineLimit(1)
    }

    // MARK: - Formatting Helpers

    private static func formatOneDecimal(_ value: Double) -> String {
        let safe = value.isFinite ? value : 0.0
        return String(format: "%.1f", locale: posixLocale, safe)
    }

    private static func gpuPrimarySubtitle(_ gpu: GPUMetrics, hasSample: Bool) -> String {
        guard hasSample else { return "Collecting telemetry…" }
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

    private static func formattedGPUMemory(_ gpu: GPUMetrics) -> String? {
        guard let bytes = gpu.inUseMemoryBytes ?? gpu.allocatedMemoryBytes else {
            return nil
        }
        let gb = Double(bytes) / 1_073_741_824.0
        return "\(formatOneDecimal(gb)) GB GPU"
    }

    private static func powerSourceSymbol(_ power: PowerThermalMetrics) -> String {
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

    private static func powerPrimarySubtitle(_ power: PowerThermalMetrics) -> String {
        let wattsText: String
        if let watts = power.systemPowerWatts {
            wattsText = "\(formatOneDecimal(watts)) W"
        } else if let adapter = power.adapterWatts {
            wattsText = "\(Int(adapter.rounded())) W AC"
        } else {
            wattsText = "-- W"
        }

        if let temp = power.temperatureCelsius {
            return "\(wattsText) · \(formatOneDecimal(temp))°C"
        }
        return wattsText
    }

    private static func powerSecondarySubtitle(_ power: PowerThermalMetrics) -> String {
        let status: String
        if power.isCharging {
            status = "Charging"
        } else if power.isExternalPowerConnected {
            status = power.batteryPercent == nil ? "AC Power" : "Plugged in"
        } else {
            status = "On Battery"
        }

        if let adapter = power.adapterWatts, power.isExternalPowerConnected, power.systemPowerWatts != nil {
            return "\(status) · \(Int(adapter.rounded()))W · \(power.thermalLevel.label)"
        }
        return "\(status) · \(power.thermalLevel.label)"
    }

    private static func thermalShortLabel(_ level: ThermalLevel) -> String {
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
}

/// Clean 60-sample live time-series chart with `100% / 50% / 0%` reference guides,
/// flat glow-free matte area fill, smooth midpoint-quadratic Bezier curve, and newest-sample dot.
private struct DashboardChartView: View {
    let values: [Double]
    let palette: CardPalette
    let topLabel: String
    let midLabel: String
    let bottomLabel: String
    var capacity: Int = 60
    var surfaceBackdropOpacity: Double = 1.0

    private var sanitizedValues: [Double] {
        values.map { raw in
            guard raw.isFinite else { return 0.0 }
            return min(max(raw, 0.0), 1.0)
        }
    }

    var body: some View {
        HStack(spacing: 6) {
            Canvas { context, size in
                guard size.width > 6, size.height > 6 else { return }

                let topInset: CGFloat = 5
                let bottomInset: CGFloat = 4
                let horizontalInset: CGFloat = 3
                let usableWidth = max(size.width - horizontalInset * 2, 1)
                let usableHeight = max(size.height - topInset - bottomInset, 1)
                let baselineY = size.height - bottomInset
                let midY = topInset + usableHeight * 0.5

                // Subtle 100%, 50%, and 0% neutral reference lines
                var topLine = Path()
                topLine.move(to: CGPoint(x: horizontalInset, y: topInset))
                topLine.addLine(to: CGPoint(x: size.width - horizontalInset, y: topInset))
                context.stroke(
                    topLine,
                    with: .color(Color.white.opacity(0.07)),
                    style: StrokeStyle(lineWidth: 0.5, dash: [2.5, 3.5])
                )

                var midLine = Path()
                midLine.move(to: CGPoint(x: horizontalInset, y: midY))
                midLine.addLine(to: CGPoint(x: size.width - horizontalInset, y: midY))
                context.stroke(
                    midLine,
                    with: .color(Color.white.opacity(0.08)),
                    style: StrokeStyle(lineWidth: 0.5, dash: [2.5, 3.5])
                )

                var baseLine = Path()
                baseLine.move(to: CGPoint(x: horizontalInset, y: baselineY))
                baseLine.addLine(to: CGPoint(x: size.width - horizontalInset, y: baselineY))
                context.stroke(
                    baseLine,
                    with: .color(Color.white.opacity(0.14)),
                    lineWidth: 0.75
                )

                let samples = sanitizedValues
                guard !samples.isEmpty else { return }

                let slotCount = max(capacity, samples.count, 2)
                let stepX = usableWidth / CGFloat(slotCount - 1)
                let startSlot = slotCount - samples.count

                let points: [CGPoint] = samples.enumerated().map { index, value in
                    let x = horizontalInset + CGFloat(startSlot + index) * stepX
                    let y = topInset + (1.0 - CGFloat(value)) * usableHeight
                    return CGPoint(x: x, y: y)
                }

                if points.count >= 2 {
                    let linePath = Self.smoothedPath(through: points)

                    var areaPath = linePath
                    if let last = points.last, let first = points.first {
                        areaPath.addLine(to: CGPoint(x: last.x, y: baselineY))
                        areaPath.addLine(to: CGPoint(x: first.x, y: baselineY))
                        areaPath.closeSubpath()
                    }

                    context.fill(areaPath, with: .color(palette.sparklineFill))
                    context.stroke(
                        linePath,
                        with: .color(palette.sparklineStroke),
                        style: StrokeStyle(lineWidth: 1.6, lineCap: .round, lineJoin: .round)
                    )
                }

                if let newest = points.last {
                    let radius: CGFloat = 2.4
                    let rect = CGRect(
                        x: newest.x - radius,
                        y: newest.y - radius,
                        width: radius * 2,
                        height: radius * 2
                    )
                    context.fill(Path(ellipseIn: rect), with: .color(palette.sparklineDotFill))
                    context.stroke(Path(ellipseIn: rect), with: .color(palette.sparklineDotStroke), lineWidth: 1.0)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(Color.black.opacity(0.16 * surfaceBackdropOpacity))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .strokeBorder(Color.white.opacity(0.08 * surfaceBackdropOpacity), lineWidth: 0.75)
            )

            // Crisp right-aligned monospaced scale labels (100% / 50% / 0%)
            VStack(alignment: .trailing, spacing: 0) {
                Text(topLabel)
                Spacer(minLength: 0)
                Text(midLabel)
                Spacer(minLength: 0)
                Text(bottomLabel)
            }
            .font(.system(size: 9, weight: .medium, design: .monospaced))
            .monospacedDigit()
            .foregroundStyle(palette.tertiaryForeground)
            .frame(width: 28, alignment: .trailing)
            .padding(.vertical, 2)
        }
        .accessibilityHidden(true)
    }

    private static func smoothedPath(through points: [CGPoint]) -> Path {
        var path = Path()
        guard let first = points.first else { return path }
        path.move(to: first)

        if points.count == 2 {
            path.addLine(to: points[1])
            return path
        }

        for index in 1..<(points.count - 1) {
            let current = points[index]
            let next = points[index + 1]
            let midpoint = CGPoint(
                x: (current.x + next.x) * 0.5,
                y: (current.y + next.y) * 0.5
            )
            path.addQuadCurve(to: midpoint, control: current)
        }

        if let last = points.last {
            path.addLine(to: last)
        }
        return path
    }
}
