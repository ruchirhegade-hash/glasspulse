import AppKit
import GlassPulseCore
import Observation
import SwiftUI

/// Immutable value snapshot rendered by `SettingsView` so the Settings Window can
/// update smoothly on every Telemetry Sample without rebuilding SwiftUI view state.
struct SettingsSnapshot: Equatable, Sendable {
    var deck: Deck
    var sample: TelemetrySample
    var historyByMetric: [MetricKind: [Double]]
    var hasReceivedLiveSample: Bool
    var isArrangeMode: Bool
    var supervisorStatus: SupervisorStatus
    var supervisorError: String?

    init(
        deck: Deck,
        sample: TelemetrySample,
        historyByMetric: [MetricKind: [Double]] = [:],
        hasReceivedLiveSample: Bool = true,
        isArrangeMode: Bool = false,
        supervisorStatus: SupervisorStatus = .disabled,
        supervisorError: String? = nil
    ) {
        self.deck = deck
        self.sample = sample
        self.historyByMetric = historyByMetric
        self.hasReceivedLiveSample = hasReceivedLiveSample
        self.isArrangeMode = isArrangeMode
        self.supervisorStatus = supervisorStatus
        self.supervisorError = supervisorError
    }
}

/// Main-actor action callbacks invoked by `SettingsView` and wired by the app coordinator.
struct SettingsActions: Sendable {
    var onToggleArrangeMode: @MainActor @Sendable () -> Void
    var onSetFloatOnTop: @MainActor @Sendable (Bool) -> Void
    var onSetCardVisible: @MainActor @Sendable (MetricKind, Bool) -> Void
    var onSetColorTheme: @MainActor @Sendable (CardColorTheme) -> Void
    var onSetGaugeStyle: @MainActor @Sendable (GlassPulseCore.GaugeStyle) -> Void
    var onSetBackgroundOpacity: @MainActor @Sendable (Double) -> Void
    var onSetNumberScale: @MainActor @Sendable (Double) -> Void
    var onSetGaugeScale: @MainActor @Sendable (Double) -> Void
    var onSetShowGraphs: @MainActor @Sendable (Bool) -> Void
    var onSetShowSecondaryStats: @MainActor @Sendable (Bool) -> Void
    var onSetMonitorMode: @MainActor @Sendable (MonitorDisplayMode) -> Void
    var onSetWindowOpacity: @MainActor @Sendable (Double) -> Void
    var onResizeAllCards: @MainActor @Sendable (CardSize) -> Void
    var onResizeCard: @MainActor @Sendable (MetricKind, CardSize) -> Void
    var onSnapCardToSpot: @MainActor @Sendable (MetricKind, UUID) -> Void
    var onDeleteSpot: @MainActor @Sendable (UUID) -> Void
    var onSetSupervisorEnabled: @MainActor @Sendable (Bool) -> Void
    var onResetLayout: @MainActor @Sendable () -> Void
    var onQuit: @MainActor @Sendable () -> Void

    init(
        onToggleArrangeMode: @escaping @MainActor @Sendable () -> Void = {},
        onSetFloatOnTop: @escaping @MainActor @Sendable (Bool) -> Void = { _ in },
        onSetCardVisible: @escaping @MainActor @Sendable (MetricKind, Bool) -> Void = { _, _ in },
        onSetColorTheme: @escaping @MainActor @Sendable (CardColorTheme) -> Void = { _ in },
        onSetGaugeStyle: @escaping @MainActor @Sendable (GlassPulseCore.GaugeStyle) -> Void = { _ in },
        onSetBackgroundOpacity: @escaping @MainActor @Sendable (Double) -> Void = { _ in },
        onSetNumberScale: @escaping @MainActor @Sendable (Double) -> Void = { _ in },
        onSetGaugeScale: @escaping @MainActor @Sendable (Double) -> Void = { _ in },
        onSetShowGraphs: @escaping @MainActor @Sendable (Bool) -> Void = { _ in },
        onSetShowSecondaryStats: @escaping @MainActor @Sendable (Bool) -> Void = { _ in },
        onSetMonitorMode: @escaping @MainActor @Sendable (MonitorDisplayMode) -> Void = { _ in },
        onSetWindowOpacity: @escaping @MainActor @Sendable (Double) -> Void = { _ in },
        onResizeAllCards: @escaping @MainActor @Sendable (CardSize) -> Void = { _ in },
        onResizeCard: @escaping @MainActor @Sendable (MetricKind, CardSize) -> Void = { _, _ in },
        onSnapCardToSpot: @escaping @MainActor @Sendable (MetricKind, UUID) -> Void = { _, _ in },
        onDeleteSpot: @escaping @MainActor @Sendable (UUID) -> Void = { _ in },
        onSetSupervisorEnabled: @escaping @MainActor @Sendable (Bool) -> Void = { _ in },
        onResetLayout: @escaping @MainActor @Sendable () -> Void = {},
        onQuit: @escaping @MainActor @Sendable () -> Void = {}
    ) {
        self.onToggleArrangeMode = onToggleArrangeMode
        self.onSetFloatOnTop = onSetFloatOnTop
        self.onSetCardVisible = onSetCardVisible
        self.onSetColorTheme = onSetColorTheme
        self.onSetGaugeStyle = onSetGaugeStyle
        self.onSetBackgroundOpacity = onSetBackgroundOpacity
        self.onSetNumberScale = onSetNumberScale
        self.onSetGaugeScale = onSetGaugeScale
        self.onSetShowGraphs = onSetShowGraphs
        self.onSetShowSecondaryStats = onSetShowSecondaryStats
        self.onSetMonitorMode = onSetMonitorMode
        self.onSetWindowOpacity = onSetWindowOpacity
        self.onResizeAllCards = onResizeAllCards
        self.onResizeCard = onResizeCard
        self.onSnapCardToSpot = onSnapCardToSpot
        self.onDeleteSpot = onDeleteSpot
        self.onSetSupervisorEnabled = onSetSupervisorEnabled
        self.onResetLayout = onResetLayout
        self.onQuit = onQuit
    }
}

/// Observable presentation model backing the standalone GlassPulse Settings Window.
/// Updating `snapshot` in place keeps ScrollView offset, ColorPicker, and Slider drag
/// state intact across live 1-second telemetry refreshes.
@MainActor
@Observable
final class SettingsViewModel {
    var snapshot: SettingsSnapshot
    let actions: SettingsActions

    init(snapshot: SettingsSnapshot, actions: SettingsActions = SettingsActions()) {
        self.snapshot = snapshot
        self.actions = actions
    }
}

/// Full native macOS Settings Window view exposing all Menu Bar controls alongside
/// Appearance, Card Size, Saved Spots, and Supervisor (Launch at Login & Keep Alive).
/// Styled in pure neutral monochrome frosted glass with zero colored glow.
struct SettingsView: View {
    private enum SizeTarget: Hashable, Identifiable {
        case all
        case card(MetricKind)

        var id: Self { self }

        var title: String {
            switch self {
            case .all:
                return "All Cards"
            case .card(.cpu):
                return "CPU"
            case .card(.memory):
                return "Memory"
            case .card(.gpu):
                return "GPU"
            case .card(.power):
                return "Power"
            }
        }

        static let allTargets: [SizeTarget] = [.all] + MetricKind.allCases.map { .card($0) }
    }

    private enum PreviewBackdrop: String, CaseIterable, Identifiable {
        case dark
        case light

        var id: String { rawValue }

        var title: String {
            switch self {
            case .dark:
                return "Dark"
            case .light:
                return "Light"
            }
        }

        var symbolName: String {
            switch self {
            case .dark:
                return "moon.fill"
            case .light:
                return "sun.max.fill"
            }
        }
    }

    @Bindable var viewModel: SettingsViewModel

    @State private var previewMetric: MetricKind = .cpu
    @State private var previewBackdrop: PreviewBackdrop = .dark

    @State private var isDraggingBackgroundOpacity = false
    @State private var isDraggingWindowOpacity = false
    @State private var isDraggingNumberScale = false
    @State private var isDraggingGaugeScale = false
    @State private var draftBackgroundOpacity: Double = AppearanceSettings.default.backgroundOpacity
    @State private var draftWindowOpacity: Double = AppearanceSettings.default.windowOpacity
    @State private var draftNumberScale: Double = AppearanceSettings.default.numberScale
    @State private var draftGaugeScale: Double = AppearanceSettings.default.gaugeScale

    @State private var selectedSizeTarget: SizeTarget = .all
    @State private var isDraggingWidth = false
    @State private var isDraggingHeight = false
    @State private var draftWidth: Double = CardSize.standard.width
    @State private var draftHeight: Double = CardSize.standard.height
    @State private var customColor: Color = Color(red: 0.45, green: 0.56, blue: 0.72)

    private var snapshot: SettingsSnapshot { viewModel.snapshot }
    private var actions: SettingsActions { viewModel.actions }
    private var deck: Deck { snapshot.deck }
    private var appearance: AppearanceSettings { deck.appearance }

    private static let opacityPresets: [(title: String, value: Double)] = [
        ("0%", 0.0),
        ("50%", 0.5),
        ("100%", 1.0),
    ]

    private static let windowOpacityPresets: [(title: String, value: Double)] = [
        ("0%", 0.0),
        ("35%", 0.35),
        ("70%", 0.70),
        ("100%", 1.0),
    ]

    private static let sizePresets: [(title: String, size: CardSize)] = [
        ("Compact", .compact),
        ("Standard", .standard),
        ("Large", .large),
    ]

    var body: some View {
        VStack(spacing: 0) {
            ScrollView(.vertical) {
                VStack(alignment: .leading, spacing: 18) {
                    headerAndQuickActionsSection
                    cardsSection
                    appearanceSection
                    cardSizeSection
                    spotsSection
                    supervisorSection
                }
                .padding(.horizontal, 16)
                .padding(.top, 14)
                .padding(.bottom, 22)
            }

            Divider()
                .opacity(0.28)

            footerBar
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
        }
        .frame(minWidth: 240, maxWidth: .infinity, minHeight: 300, maxHeight: .infinity)
        .onAppear {
            syncLocalControlsFromSnapshot()
        }
        .onChange(of: selectedSizeTarget) { _, _ in
            isDraggingWidth = false
            isDraggingHeight = false
            draftWidth = selectedTargetCardSize.width
            draftHeight = selectedTargetCardSize.height
        }
        .onChange(of: selectedTargetCardSize) { _, newSize in
            if !isDraggingWidth {
                draftWidth = newSize.width
            }
            if !isDraggingHeight {
                draftHeight = newSize.height
            }
        }
        .onChange(of: appearance.backgroundOpacity) { _, newValue in
            if !isDraggingBackgroundOpacity {
                draftBackgroundOpacity = newValue
            }
        }
        .onChange(of: appearance.windowOpacity) { _, newValue in
            if !isDraggingWindowOpacity {
                draftWindowOpacity = newValue
            }
        }
        .onChange(of: appearance.numberScale) { _, newValue in
            if !isDraggingNumberScale {
                draftNumberScale = newValue
            }
        }
        .onChange(of: appearance.gaugeScale) { _, newValue in
            if !isDraggingGaugeScale {
                draftGaugeScale = newValue
            }
        }
        .onChange(of: appearance.colorTheme) { _, newTheme in
            syncCustomColor(from: newTheme)
        }
    }

    // MARK: - 1. Header & Quick Actions

    private var headerAndQuickActionsSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .center, spacing: 10) {
                ZStack {
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .fill(Color.primary.opacity(0.08))
                        .overlay(
                            RoundedRectangle(cornerRadius: 9, style: .continuous)
                                .strokeBorder(Color.primary.opacity(0.14), lineWidth: 0.6)
                        )
                    Image(systemName: "waveform.path.ecg")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(.primary)
                }
                .frame(width: 34, height: 34)

                VStack(alignment: .leading, spacing: 2) {
                    Text("GlassPulse")
                        .font(.system(size: 16, weight: .semibold, design: .rounded))
                        .foregroundStyle(.primary)

                    Text("Frosted desktop telemetry Deck")
                        .font(.system(size: 11.5, weight: .regular, design: .rounded))
                        .foregroundStyle(.secondary)
                }

                Spacer()

                statusPill(
                    text: snapshot.isArrangeMode
                        ? "Arrange Mode"
                        : "Thermal · \(snapshot.sample.power.thermalLevel.label)",
                    isEmphasized: snapshot.isArrangeMode
                )
            }

            // Live 4-metric monochrome readout strip
            LazyVGrid(
                columns: [GridItem(.adaptive(minimum: 84), spacing: 8)],
                spacing: 8
            ) {
                ForEach(MetricKind.allCases) { metric in
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(spacing: 4) {
                            Image(systemName: metric.symbolName)
                                .font(.system(size: 10, weight: .semibold))
                                .foregroundStyle(.secondary)
                            Text(metric.shortTitle)
                                .font(.system(size: 10.5, weight: .medium, design: .rounded))
                                .foregroundStyle(.secondary)
                        }

                        Text(compactMetricReadout(for: metric))
                            .font(.system(size: 14, weight: .semibold, design: .rounded))
                            .monospacedDigit()
                            .foregroundStyle(.primary)
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 11)
                    .padding(.vertical, 9)
                    .background(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(Color.primary.opacity(0.055))
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .strokeBorder(Color.primary.opacity(0.10), lineWidth: 0.5)
                    )
                }
            }

            // Quick Actions: Arrange Mode & Float on Top
            sectionContainer {
                VStack(spacing: 0) {
                    Button {
                        actions.onToggleArrangeMode()
                    } label: {
                        HStack(spacing: 10) {
                            Image(
                                systemName: snapshot.isArrangeMode
                                    ? "checkmark.circle.fill"
                                    : "arrow.up.and.down.and.arrow.left.and.right"
                            )
                            .font(.system(size: 13.5, weight: .semibold))

                            VStack(alignment: .leading, spacing: 1.5) {
                                Text(snapshot.isArrangeMode ? "Done Arranging" : "Arrange Mode")
                                    .font(.system(size: 13, weight: .semibold, design: .rounded))

                                Text(
                                    snapshot.isArrangeMode
                                        ? "Drag or corner-resize any Card on desktop"
                                        : "Drag or resize Cards on desktop"
                                )
                                .font(.system(size: 11, weight: .regular, design: .rounded))
                                .opacity(snapshot.isArrangeMode ? 0.82 : 0.70)
                            }

                            Spacer()

                            Text(snapshot.isArrangeMode ? "Esc" : "⌘⇧A")
                                .font(.system(size: 10.5, weight: .semibold, design: .monospaced))
                                .padding(.horizontal, 7)
                                .padding(.vertical, 3)
                                .background(
                                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                                        .fill(
                                            snapshot.isArrangeMode
                                                ? Color(nsColor: .windowBackgroundColor).opacity(0.18)
                                                : Color.primary.opacity(0.08)
                                        )
                                )
                        }
                        .foregroundStyle(
                            snapshot.isArrangeMode
                                ? Color(nsColor: .windowBackgroundColor)
                                : Color.primary
                        )
                        .padding(.horizontal, 12)
                        .padding(.vertical, 10)
                        .frame(maxWidth: .infinity)
                        .background(
                            RoundedRectangle(cornerRadius: 9, style: .continuous)
                                .fill(
                                    snapshot.isArrangeMode
                                        ? Color.primary
                                        : Color.primary.opacity(0.075)
                                )
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 9, style: .continuous)
                                .strokeBorder(
                                    snapshot.isArrangeMode
                                        ? Color.primary.opacity(0.9)
                                        : Color.primary.opacity(0.12),
                                    lineWidth: 0.6
                                )
                        )
                    }
                    .buttonStyle(.plain)
                    .keyboardShortcut("a", modifiers: [.command, .shift])
                    .padding(10)

                    rowDivider

                    HStack(spacing: 10) {
                        Image(systemName: "macwindow.on.rectangle")
                            .font(.system(size: 12.5, weight: .semibold))
                            .foregroundStyle(.secondary)
                            .frame(width: 20)

                        VStack(alignment: .leading, spacing: 1.5) {
                            Text("Float on Top")
                                .font(.system(size: 12.5, weight: .medium, design: .rounded))
                                .foregroundStyle(.primary)

                            Text("Keep locked Cards above normal application windows")
                                .font(.system(size: 11, weight: .regular, design: .rounded))
                                .foregroundStyle(.secondary)
                        }

                        Spacer()

                        Toggle(
                            "",
                            isOn: Binding(
                                get: { deck.floatOnTop },
                                set: { actions.onSetFloatOnTop($0) }
                            )
                        )
                        .labelsHidden()
                        .toggleStyle(.switch)
                        .controlSize(.small)
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 10)
                }
            }
        }
    }

    // MARK: - 2. Cards Section

    private var cardsSection: some View {
        let visibleCount = MetricKind.allCases.filter { cardLayout(for: $0).isVisible }.count

        return VStack(alignment: .leading, spacing: 8) {
            sectionHeader(title: "Cards", detail: "\(visibleCount) of \(MetricKind.allCases.count) visible")

            sectionContainer {
                VStack(spacing: 0) {
                    ForEach(Array(MetricKind.allCases.enumerated()), id: \.element.id) { index, metric in
                        cardRow(for: metric)
                        if index < MetricKind.allCases.count - 1 {
                            rowDivider
                        }
                    }
                }
            }
        }
    }

    private func cardRow(for metric: MetricKind) -> some View {
        let layout = cardLayout(for: metric)

        return HStack(spacing: 10) {
            ZStack {
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .fill(Color.primary.opacity(layout.isVisible ? 0.08 : 0.04))
                Image(systemName: metric.symbolName)
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(layout.isVisible ? .primary : .tertiary)
            }
            .frame(width: 26, height: 26)

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(metric.title)
                        .font(.system(size: 12.5, weight: .semibold, design: .rounded))
                        .foregroundStyle(layout.isVisible ? .primary : .secondary)

                    Text(compactMetricReadout(for: metric))
                        .font(.system(size: 11.5, weight: .semibold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(layout.isVisible ? .secondary : .tertiary)
                }

                Text(secondaryMetricSummary(for: metric))
                    .font(.system(size: 10.5, weight: .regular, design: .rounded))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }

            Spacer(minLength: 8)

            if layout.isVisible {
                HStack(spacing: 5) {
                    Text(ScreenCoordinateConverter.formatCoordinates(layout.point))
                        .font(.system(size: 10.5, weight: .medium, design: .monospaced))
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 3)
                        .background(
                            RoundedRectangle(cornerRadius: 5, style: .continuous)
                                .fill(Color.primary.opacity(0.06))
                        )

                    Menu {
                        ForEach(Self.sizePresets, id: \.title) { preset in
                            Button {
                                actions.onResizeCard(metric, preset.size)
                            } label: {
                                let label = "\(preset.title) (\(preset.size.formattedDimensions))"
                                if layout.size == preset.size {
                                    Label(label, systemImage: "checkmark")
                                } else {
                                    Text(label)
                                }
                            }
                        }
                    } label: {
                        Text(layout.size.formattedDimensions)
                            .font(.system(size: 10.5, weight: .medium, design: .monospaced))
                            .monospacedDigit()
                            .foregroundStyle(.secondary)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 3)
                            .background(
                                RoundedRectangle(cornerRadius: 5, style: .continuous)
                                    .fill(Color.primary.opacity(0.06))
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: 5, style: .continuous)
                                    .strokeBorder(Color.primary.opacity(0.10), lineWidth: 0.5)
                            )
                    }
                    .menuStyle(.borderlessButton)
                    .menuIndicator(.hidden)
                    .fixedSize()
                    .help("Choose a size preset for the \(metric.title) Card")
                }
            } else {
                Text("Hidden · \(layout.size.formattedDimensions)")
                    .font(.system(size: 10.5, weight: .medium, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(.tertiary)
                    .padding(.horizontal, 4)
            }

            Toggle(
                "",
                isOn: Binding(
                    get: { cardLayout(for: metric).isVisible },
                    set: { actions.onSetCardVisible(metric, $0) }
                )
            )
            .labelsHidden()
            .toggleStyle(.switch)
            .controlSize(.small)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
    }

    // MARK: - 3. Appearance Section

    private var appearanceSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            sectionHeader(title: "Appearance", detail: appearanceHeaderDetail)

            sectionContainer {
                VStack(alignment: .leading, spacing: 0) {
                    livePreviewBlock
                        .padding(12)

                    rowDivider

                    windowOpacityBlock
                        .padding(12)

                    rowDivider

                    monitorModeBlock
                        .padding(12)

                    rowDivider

                    backgroundOpacityBlock
                        .padding(12)

                    rowDivider

                    gaugeStyleBlock
                        .padding(12)

                    rowDivider

                    scalesBlock
                        .padding(12)

                    rowDivider

                    VStack(alignment: .leading, spacing: 10) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Color Theme")
                                .font(.system(size: 12.5, weight: .medium, design: .rounded))
                                .foregroundStyle(.primary)

                            Text("Pure monochrome frosted glass by default. Optional tints render flat with zero glow.")
                                .font(.system(size: 11, weight: .regular, design: .rounded))
                                .foregroundStyle(.secondary)
                        }

                        // Built-in Color Theme presets
                        LazyVGrid(
                            columns: [GridItem(.adaptive(minimum: 56), spacing: 8)],
                            spacing: 8
                        ) {
                            ForEach(CardColorTheme.presets, id: \.self) { theme in
                                colorThemePresetButton(theme)
                            }
                        }

                        // Custom flat tint picker
                        HStack(spacing: 10) {
                            Button {
                                applyCustomColor(customColor)
                            } label: {
                                HStack(spacing: 8) {
                                    flatSwatchCircle(
                                        color: customColor,
                                        isMonochromeSwatch: false,
                                        isSelected: isCustomThemeSelected
                                    )

                                    VStack(alignment: .leading, spacing: 1) {
                                        Text("Custom Tint")
                                            .font(.system(size: 12, weight: .medium, design: .rounded))
                                            .foregroundStyle(.primary)

                                        Text(customHexSubtitle)
                                            .font(.system(size: 10.5, weight: .regular, design: .monospaced))
                                            .foregroundStyle(.secondary)
                                    }
                                }
                            }
                            .buttonStyle(.plain)

                            Spacer()

                            ColorPicker(
                                "Custom Color Theme",
                                selection: Binding(
                                    get: { customColor },
                                    set: { newColor in
                                        customColor = newColor
                                        applyCustomColor(newColor)
                                    }
                                ),
                                supportsOpacity: false
                            )
                            .labelsHidden()
                            .help("Pick a flat custom tint for Cards")
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 8)
                        .background(
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .fill(Color.primary.opacity(isCustomThemeSelected ? 0.08 : 0.04))
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .strokeBorder(
                                    Color.primary.opacity(isCustomThemeSelected ? 0.45 : 0.10),
                                    lineWidth: isCustomThemeSelected ? 1.0 : 0.5
                                )
                        )
                    }
                    .padding(12)

                    rowDivider

                    toggleRow(
                        title: "Show Graphs",
                        subtitle: "Display 60-sample sparklines on Cards",
                        symbolName: "chart.xyaxis.line",
                        isOn: Binding(
                            get: { appearance.showGraphs },
                            set: { actions.onSetShowGraphs($0) }
                        )
                    )

                    rowDivider

                    toggleRow(
                        title: "Show Secondary Stats",
                        subtitle: "Display detailed breakdowns and badges on Cards",
                        symbolName: "list.bullet.rectangle",
                        isOn: Binding(
                            get: { appearance.showSecondaryStats },
                            set: { actions.onSetShowSecondaryStats($0) }
                        )
                    )
                }
            }
        }
    }

    private var livePreviewBlock: some View {
        let previewSize = livePreviewCardSize

        return VStack(alignment: .leading, spacing: 10) {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 8) {
                    previewMetricButtons
                    Spacer(minLength: 8)
                    previewBackdropToggle
                }

                VStack(alignment: .leading, spacing: 6) {
                    previewMetricButtons
                    previewBackdropToggle
                }
            }

            GeometryReader { proxy in
                let maxCardWidth = max(1, proxy.size.width - 28)
                let maxCardHeight = max(1, proxy.size.height - 24)
                let cardWidth = CGFloat(previewSize.width)
                let cardHeight = CGFloat(previewSize.height)
                let fitScale = min(1.0, min(maxCardWidth / cardWidth, maxCardHeight / cardHeight))

                ZStack {
                    previewWallpaperBackdrop(for: previewBackdrop)

                    GlassCardView(
                        metric: previewMetric,
                        sample: snapshot.sample,
                        history: previewHistory(for: previewMetric),
                        screenPoint: cardLayout(for: previewMetric).point,
                        isArrangeMode: false,
                        spots: deck.spots,
                        appearance: livePreviewAppearance,
                        cardSize: previewSize,
                        usesSystemVibrancy: false
                    )
                    .frame(width: cardWidth, height: cardHeight)
                    .scaleEffect(fitScale)
                    .allowsHitTesting(false)
                }
                .frame(width: proxy.size.width, height: proxy.size.height)
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .strokeBorder(Color.primary.opacity(0.14), lineWidth: 0.6)
                )
            }
            .frame(height: 186)
        }
    }

    private var previewMetricButtons: some View {
        HStack(spacing: 4) {
            ForEach(MetricKind.allCases) { metric in
                let isSelected = previewMetric == metric
                Button {
                    previewMetric = metric
                } label: {
                    Text(metric.shortTitle.uppercased())
                        .font(.system(size: 10, weight: .semibold, design: .rounded))
                        .foregroundStyle(
                            isSelected
                                ? Color(nsColor: .windowBackgroundColor)
                                : .secondary
                        )
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(
                            Capsule(style: .continuous)
                                .fill(isSelected ? Color.primary : Color.primary.opacity(0.06))
                        )
                }
                .buttonStyle(.plain)
                .help("Preview the \(metric.title) Card")
            }
        }
    }

    private var previewBackdropToggle: some View {
        HStack(spacing: 2) {
            ForEach(PreviewBackdrop.allCases) { backdrop in
                let isSelected = previewBackdrop == backdrop
                Button {
                    previewBackdrop = backdrop
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: backdrop.symbolName)
                            .font(.system(size: 9.5, weight: .semibold))
                        Text(backdrop.title)
                            .font(.system(size: 10, weight: .semibold, design: .rounded))
                    }
                    .foregroundStyle(
                        isSelected
                            ? Color(nsColor: .windowBackgroundColor)
                            : .secondary
                    )
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(
                        Capsule(style: .continuous)
                            .fill(isSelected ? Color.primary : Color.clear)
                    )
                }
                .buttonStyle(.plain)
                .help("Preview over a \(backdrop.title.lowercased()) neutral wallpaper")
            }
        }
        .padding(2)
        .background(
            Capsule(style: .continuous)
                .fill(Color.primary.opacity(0.06))
        )
        .overlay(
            Capsule(style: .continuous)
                .strokeBorder(Color.primary.opacity(0.10), lineWidth: 0.5)
        )
    }

    private var windowOpacityBlock: some View {
        VStack(alignment: .leading, spacing: 9) {
            sliderRow(
                title: "App Window Opacity",
                valueText: Self.formatPercent(activeWindowOpacity),
                value: quantizedSliderBinding(
                    activeValue: activeWindowOpacity,
                    draft: $draftWindowOpacity,
                    isDragging: $isDraggingWindowOpacity,
                    clamp: AppearanceSettings.clampOpacity,
                    commit: actions.onSetWindowOpacity
                ),
                range: AppearanceSettings.backgroundOpacityRange,
                step: 0.01,
                onEditingChanged: sliderEditingHandler(
                    isDragging: $isDraggingWindowOpacity,
                    draft: $draftWindowOpacity,
                    persistedValue: appearance.windowOpacity,
                    clamp: AppearanceSettings.clampOpacity,
                    commit: actions.onSetWindowOpacity
                )
            )

            HStack(spacing: 6) {
                ForEach(Self.windowOpacityPresets, id: \.title) { preset in
                    let isSelected = abs(activeWindowOpacity - preset.value) < 0.005
                    Button {
                        isDraggingWindowOpacity = false
                        draftWindowOpacity = preset.value
                        actions.onSetWindowOpacity(preset.value)
                    } label: {
                        Text(preset.title)
                            .font(.system(size: 10.5, weight: .semibold, design: .monospaced))
                            .monospacedDigit()
                            .foregroundStyle(
                                isSelected
                                    ? Color(nsColor: .windowBackgroundColor)
                                    : .secondary
                            )
                            .padding(.horizontal, 9)
                            .padding(.vertical, 3.5)
                            .background(
                                Capsule(style: .continuous)
                                    .fill(isSelected ? Color.primary : Color.primary.opacity(0.06))
                            )
                            .overlay(
                                Capsule(style: .continuous)
                                    .strokeBorder(
                                        Color.primary.opacity(isSelected ? 0.90 : 0.10),
                                        lineWidth: 0.5
                                    )
                            )
                    }
                    .buttonStyle(.plain)
                }

                Spacer(minLength: 8)
            }

            Text("Adjusts this GlassPulse window's frosted backdrop and section boxes independently from desktop Cards.")
                .font(.system(size: 11, weight: .regular, design: .rounded))
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var monitorModeBlock: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Text("Monitor Mode")
                    .font(.system(size: 12.5, weight: .medium, design: .rounded))
                    .foregroundStyle(.primary)

                Spacer(minLength: 6)

                Text("⌘⇧M")
                    .font(.system(size: 10, weight: .semibold, design: .monospaced))
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(
                        RoundedRectangle(cornerRadius: 5, style: .continuous)
                            .fill(Color.primary.opacity(0.07))
                    )
            }

            Picker(
                "Monitor Mode",
                selection: Binding(
                    get: { appearance.monitorMode },
                    set: { actions.onSetMonitorMode($0) }
                )
            ) {
                ForEach(MonitorDisplayMode.allCases) { mode in
                    Text(mode.displayName)
                        .tag(mode)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()

            Text("Side mode shows only live percentages and the #1 top process.")
                .font(.system(size: 11, weight: .regular, design: .rounded))
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func previewWallpaperBackdrop(for backdrop: PreviewBackdrop) -> some View {
        let isDark = backdrop == .dark
        let gradientColors: [Color] = isDark
            ? [
                Color(white: 0.10),
                Color(white: 0.17),
                Color(white: 0.12),
            ]
            : [
                Color(white: 0.58),
                Color(white: 0.70),
                Color(white: 0.56),
            ]

        return ZStack {
            LinearGradient(
                colors: gradientColors,
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )

            Canvas { context, size in
                let w = size.width
                let h = size.height

                // Diagonal tonal plane for neutral wallpaper depth behind transparent Cards
                var band = Path()
                band.move(to: CGPoint(x: w * 0.14, y: 0))
                band.addLine(to: CGPoint(x: w * 0.68, y: 0))
                band.addLine(to: CGPoint(x: w * 0.44, y: h))
                band.addLine(to: CGPoint(x: w * -0.06, y: h))
                band.closeSubpath()
                context.fill(
                    band,
                    with: .color(isDark ? Color.white.opacity(0.055) : Color.black.opacity(0.06))
                )

                // Subtle architectural curves so Background Opacity transitions remain clearly legible
                let leftCircle = Path(
                    ellipseIn: CGRect(x: w * 0.04, y: h * 0.16, width: h * 0.92, height: h * 0.92)
                )
                context.fill(
                    leftCircle,
                    with: .color(isDark ? Color.white.opacity(0.04) : Color.white.opacity(0.10))
                )
                context.stroke(
                    leftCircle,
                    with: .color(isDark ? Color.white.opacity(0.09) : Color.white.opacity(0.22)),
                    lineWidth: 0.75
                )

                let rightCircle = Path(
                    ellipseIn: CGRect(x: w * 0.56, y: -h * 0.22, width: h * 1.05, height: h * 1.05)
                )
                context.fill(
                    rightCircle,
                    with: .color(isDark ? Color.black.opacity(0.18) : Color.black.opacity(0.08))
                )
                context.stroke(
                    rightCircle,
                    with: .color(isDark ? Color.white.opacity(0.08) : Color.white.opacity(0.16)),
                    lineWidth: 0.75
                )
            }
            .allowsHitTesting(false)
        }
    }

    private var gaugeStyleBlock: some View {
        VStack(alignment: .leading, spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Gauge Style")
                    .font(.system(size: 12.5, weight: .medium, design: .rounded))
                    .foregroundStyle(.primary)

                Text("Choose how each Card renders its primary Gauge readout.")
                    .font(.system(size: 11, weight: .regular, design: .rounded))
                    .foregroundStyle(.secondary)
            }

            LazyVGrid(
                columns: [GridItem(.adaptive(minimum: 62), spacing: 7)],
                spacing: 7
            ) {
                ForEach(GlassPulseCore.GaugeStyle.allCases) { style in
                    gaugeStyleButton(style)
                }
            }
        }
    }

    private func gaugeStyleButton(_ style: GlassPulseCore.GaugeStyle) -> some View {
        let isSelected = appearance.gaugeStyle == style
        let foreground: Color = isSelected ? Color(nsColor: .windowBackgroundColor) : .primary
        let mutedForeground: Color = isSelected
            ? Color(nsColor: .windowBackgroundColor).opacity(0.35)
            : Color.primary.opacity(0.22)

        return Button {
            actions.onSetGaugeStyle(style)
        } label: {
            VStack(spacing: 6) {
                gaugeStyleGlyph(style, activeColor: foreground, trackColor: mutedForeground)
                    .frame(width: 26, height: 18)

                Text(style.displayName)
                    .font(.system(size: 10.5, weight: isSelected ? .semibold : .medium, design: .rounded))
                    .foregroundStyle(isSelected ? Color(nsColor: .windowBackgroundColor) : .secondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.78)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 8)
            .padding(.horizontal, 4)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(isSelected ? Color.primary : Color.primary.opacity(0.045))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .strokeBorder(
                        Color.primary.opacity(isSelected ? 0.90 : 0.10),
                        lineWidth: isSelected ? 0.8 : 0.5
                    )
            )
        }
        .buttonStyle(.plain)
        .help("Use \(style.displayName) Gauge Style")
    }

    @ViewBuilder
    private func gaugeStyleGlyph(_ style: GlassPulseCore.GaugeStyle, activeColor: Color, trackColor: Color) -> some View {
        switch style {
        case .ring:
            ZStack {
                Circle()
                    .stroke(trackColor, lineWidth: 2.2)
                Circle()
                    .trim(from: 0, to: 0.72)
                    .stroke(activeColor, style: StrokeStyle(lineWidth: 2.2, lineCap: .round))
                    .rotationEffect(.degrees(-90))
            }
            .frame(width: 15, height: 15)

        case .bar:
            ZStack(alignment: .leading) {
                Capsule(style: .continuous)
                    .fill(trackColor)
                    .frame(width: 22, height: 5)
                Capsule(style: .continuous)
                    .fill(activeColor)
                    .frame(width: 15, height: 5)
            }

        case .arc:
            ZStack {
                Circle()
                    .trim(from: 0, to: 240.0 / 360.0)
                    .stroke(trackColor, style: StrokeStyle(lineWidth: 2.2, lineCap: .round))
                    .rotationEffect(.degrees(150))
                Circle()
                    .trim(from: 0, to: (240.0 / 360.0) * 0.72)
                    .stroke(activeColor, style: StrokeStyle(lineWidth: 2.2, lineCap: .round))
                    .rotationEffect(.degrees(150))
            }
            .frame(width: 16, height: 16)

        case .segmented:
            HStack(spacing: 2) {
                ForEach(0..<5, id: \.self) { index in
                    RoundedRectangle(cornerRadius: 1, style: .continuous)
                        .fill(index < 3 ? activeColor : trackColor)
                        .frame(width: 2.6, height: 11)
                }
            }

        case .numberOnly:
            Text("72%")
                .font(.system(size: 10.5, weight: .bold, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(activeColor)
        }
    }

    private var backgroundOpacityBlock: some View {
        VStack(alignment: .leading, spacing: 9) {
            sliderRow(
                title: "Background Opacity",
                valueText: Self.formatPercent(activeBackgroundOpacity),
                value: quantizedSliderBinding(
                    activeValue: activeBackgroundOpacity,
                    draft: $draftBackgroundOpacity,
                    isDragging: $isDraggingBackgroundOpacity,
                    clamp: AppearanceSettings.clampOpacity,
                    commit: actions.onSetBackgroundOpacity
                ),
                range: AppearanceSettings.backgroundOpacityRange,
                step: 0.01,
                onEditingChanged: sliderEditingHandler(
                    isDragging: $isDraggingBackgroundOpacity,
                    draft: $draftBackgroundOpacity,
                    persistedValue: appearance.backgroundOpacity,
                    clamp: AppearanceSettings.clampOpacity,
                    commit: actions.onSetBackgroundOpacity
                )
            )

            HStack(spacing: 6) {
                ForEach(Self.opacityPresets, id: \.title) { preset in
                    let isSelected = abs(activeBackgroundOpacity - preset.value) < 0.005
                    Button {
                        isDraggingBackgroundOpacity = false
                        draftBackgroundOpacity = preset.value
                        actions.onSetBackgroundOpacity(preset.value)
                    } label: {
                        Text(preset.title)
                            .font(.system(size: 10.5, weight: .semibold, design: .monospaced))
                            .monospacedDigit()
                            .foregroundStyle(
                                isSelected
                                    ? Color(nsColor: .windowBackgroundColor)
                                    : .secondary
                            )
                            .padding(.horizontal, 9)
                            .padding(.vertical, 3.5)
                            .background(
                                Capsule(style: .continuous)
                                    .fill(isSelected ? Color.primary : Color.primary.opacity(0.06))
                            )
                            .overlay(
                                Capsule(style: .continuous)
                                    .strokeBorder(
                                        Color.primary.opacity(isSelected ? 0.90 : 0.10),
                                        lineWidth: 0.5
                                    )
                            )
                    }
                    .buttonStyle(.plain)
                }

                Spacer(minLength: 8)
            }

            Text("0% hides the background box and shadow while keeping text crisp.")
                .font(.system(size: 11, weight: .regular, design: .rounded))
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var scalesBlock: some View {
        let isGaugeScaleInactive = appearance.gaugeStyle == .numberOnly

        return VStack(alignment: .leading, spacing: 12) {
            sliderRow(
                title: "Number Scale",
                valueText: Self.formatPercent(activeNumberScale),
                value: quantizedSliderBinding(
                    activeValue: activeNumberScale,
                    draft: $draftNumberScale,
                    isDragging: $isDraggingNumberScale,
                    clamp: AppearanceSettings.clampScale,
                    commit: actions.onSetNumberScale
                ),
                range: AppearanceSettings.scaleRange,
                step: 0.01,
                onEditingChanged: sliderEditingHandler(
                    isDragging: $isDraggingNumberScale,
                    draft: $draftNumberScale,
                    persistedValue: appearance.numberScale,
                    clamp: AppearanceSettings.clampScale,
                    commit: actions.onSetNumberScale
                )
            )

            VStack(alignment: .leading, spacing: 4) {
                sliderRow(
                    title: "Gauge Scale",
                    valueText: Self.formatPercent(activeGaugeScale),
                    value: quantizedSliderBinding(
                        activeValue: activeGaugeScale,
                        draft: $draftGaugeScale,
                        isDragging: $isDraggingGaugeScale,
                        clamp: AppearanceSettings.clampScale,
                        commit: actions.onSetGaugeScale
                    ),
                    range: AppearanceSettings.scaleRange,
                    step: 0.01,
                    onEditingChanged: sliderEditingHandler(
                        isDragging: $isDraggingGaugeScale,
                        draft: $draftGaugeScale,
                        persistedValue: appearance.gaugeScale,
                        clamp: AppearanceSettings.clampScale,
                        commit: actions.onSetGaugeScale
                    )
                )
                .disabled(isGaugeScaleInactive)
                .opacity(isGaugeScaleInactive ? 0.52 : 1.0)

                if isGaugeScaleInactive {
                    Text("Gauge Scale is preserved for other Gauge Styles and disabled in Number Only.")
                        .font(.system(size: 10.5, weight: .regular, design: .rounded))
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            if hasNonDefaultScales {
                HStack {
                    Spacer()

                    Button {
                        resetScales()
                    } label: {
                        Label("Reset Scales (100%)", systemImage: "arrow.counterclockwise")
                            .font(.system(size: 11, weight: .semibold, design: .rounded))
                            .foregroundStyle(.primary)
                            .padding(.horizontal, 9)
                            .padding(.vertical, 4.5)
                            .background(
                                RoundedRectangle(cornerRadius: 6, style: .continuous)
                                    .fill(Color.primary.opacity(0.075))
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: 6, style: .continuous)
                                    .strokeBorder(Color.primary.opacity(0.14), lineWidth: 0.5)
                            )
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private func colorThemePresetButton(_ theme: CardColorTheme) -> some View {
        let isSelected = appearance.colorTheme == theme

        return Button {
            actions.onSetColorTheme(theme)
        } label: {
            VStack(spacing: 6) {
                flatSwatchCircle(
                    color: swatchColor(for: theme),
                    isMonochromeSwatch: theme == .monochrome,
                    isSelected: isSelected
                )

                Text(theme.displayName)
                    .font(.system(size: 10.5, weight: isSelected ? .semibold : .medium, design: .rounded))
                    .foregroundStyle(isSelected ? .primary : .secondary)
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 8)
            .padding(.horizontal, 4)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(Color.primary.opacity(isSelected ? 0.09 : 0.04))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .strokeBorder(
                        Color.primary.opacity(isSelected ? 0.55 : 0.10),
                        lineWidth: isSelected ? 1.0 : 0.5
                    )
            )
        }
        .buttonStyle(.plain)
    }

    private func flatSwatchCircle(
        color: Color,
        isMonochromeSwatch: Bool,
        isSelected: Bool
    ) -> some View {
        ZStack {
            if isMonochromeSwatch {
                Circle()
                    .fill(Color.primary.opacity(0.14))
                    .overlay(
                        Circle()
                            .trim(from: 0, to: 0.5)
                            .fill(Color.primary.opacity(0.72))
                            .rotationEffect(.degrees(-45))
                    )
            } else {
                Circle()
                    .fill(color)
            }

            Circle()
                .strokeBorder(
                    Color.primary.opacity(isSelected ? 0.85 : 0.22),
                    lineWidth: isSelected ? 1.5 : 0.6
                )
        }
        .frame(width: 22, height: 22)
    }

    // MARK: - 4. Card Size Section

    private var cardSizeSection: some View {
        let activeSize = CardSize(width: activeWidth, height: activeHeight).clamped()
        let headerDetail: String = switch selectedSizeTarget {
        case .all:
            uniformCardSize?.formattedDimensions ?? "Mixed sizes"
        case .card(let metric):
            "\(metric.title) · \(cardLayout(for: metric).size.formattedDimensions)"
        }
        let matchingPresetSize: CardSize? = switch selectedSizeTarget {
        case .all:
            uniformCardSize
        case .card(let metric):
            cardLayout(for: metric).size
        }

        return VStack(alignment: .leading, spacing: 8) {
            sectionHeader(title: "Card Size", detail: headerDetail)

            sectionContainer {
                VStack(alignment: .leading, spacing: 0) {
                    // Target picker (All Cards or individual Card)
                    Picker("Target Card", selection: $selectedSizeTarget) {
                        ForEach(SizeTarget.allTargets) { target in
                            Text(target.title)
                                .tag(target)
                        }
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .padding(.horizontal, 12)
                    .padding(.top, 12)
                    .padding(.bottom, 10)

                    rowDivider

                    // Size presets
                    HStack(spacing: 8) {
                        ForEach(Self.sizePresets, id: \.title) { preset in
                            let isSelected = matchingPresetSize == preset.size
                            Button {
                                draftWidth = preset.size.width
                                draftHeight = preset.size.height
                                applySizeToSelectedTarget(preset.size)
                            } label: {
                                VStack(spacing: 2) {
                                    Text(preset.title)
                                        .font(.system(size: 12, weight: .semibold, design: .rounded))
                                        .foregroundStyle(isSelected ? Color(nsColor: .windowBackgroundColor) : .primary)

                                    Text(preset.size.formattedDimensions)
                                        .font(.system(size: 10.5, weight: .medium, design: .monospaced))
                                        .monospacedDigit()
                                        .foregroundStyle(
                                            isSelected
                                                ? Color(nsColor: .windowBackgroundColor).opacity(0.82)
                                                : .secondary
                                        )
                                }
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 8)
                                .background(
                                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                                        .fill(isSelected ? Color.primary : Color.primary.opacity(0.055))
                                )
                                .overlay(
                                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                                        .strokeBorder(
                                            Color.primary.opacity(isSelected ? 0.9 : 0.10),
                                            lineWidth: 0.6
                                        )
                                )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(12)

                    rowDivider

                    // Width & Height sliders
                    VStack(alignment: .leading, spacing: 12) {
                        sliderRow(
                            title: "Width",
                            valueText: "\(Int(activeSize.width.rounded())) pt",
                            value: Binding(
                                get: { activeWidth },
                                set: { newValue in
                                    let rounded = newValue.rounded()
                                    let previous = draftWidth.rounded()
                                    draftWidth = rounded
                                    if rounded != previous || !isDraggingWidth {
                                        let target = CardSize(width: rounded, height: activeHeight).clamped()
                                        applySizeToSelectedTarget(target)
                                    }
                                }
                            ),
                            range: CardSize.minimum.width...CardSize.maximum.width,
                            onEditingChanged: { editing in
                                isDraggingWidth = editing
                                if !editing {
                                    let target = CardSize(width: draftWidth, height: activeHeight).clamped()
                                    if target != selectedTargetCardSize {
                                        applySizeToSelectedTarget(target)
                                    }
                                }
                            }
                        )

                        sliderRow(
                            title: "Height",
                            valueText: "\(Int(activeSize.height.rounded())) pt",
                            value: Binding(
                                get: { activeHeight },
                                set: { newValue in
                                    let rounded = newValue.rounded()
                                    let previous = draftHeight.rounded()
                                    draftHeight = rounded
                                    if rounded != previous || !isDraggingHeight {
                                        let target = CardSize(width: activeWidth, height: rounded).clamped()
                                        applySizeToSelectedTarget(target)
                                    }
                                }
                            ),
                            range: CardSize.minimum.height...CardSize.maximum.height,
                            onEditingChanged: { editing in
                                isDraggingHeight = editing
                                if !editing {
                                    let target = CardSize(width: activeWidth, height: draftHeight).clamped()
                                    if target != selectedTargetCardSize {
                                        applySizeToSelectedTarget(target)
                                    }
                                }
                            }
                        )

                        Text(sizeSectionCaption)
                            .font(.system(size: 11, weight: .regular, design: .rounded))
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(12)
                }
            }
        }
    }

    private func sliderRow(
        title: String,
        valueText: String,
        value: Binding<Double>,
        range: ClosedRange<Double>,
        step: Double = 1,
        onEditingChanged: @escaping (Bool) -> Void
    ) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack {
                Text(title)
                    .font(.system(size: 12, weight: .medium, design: .rounded))
                    .foregroundStyle(.primary)

                Spacer()

                Text(valueText)
                    .font(.system(size: 11, weight: .medium, design: .monospaced))
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
            }

            Slider(
                value: value,
                in: range,
                step: step,
                onEditingChanged: onEditingChanged
            )
            .controlSize(.small)
        }
    }

    // MARK: - 5. Saved Spots Section

    private var spotsSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            sectionHeader(
                title: "Saved Spots",
                detail: deck.spots.isEmpty ? nil : "\(deck.spots.count)"
            )

            sectionContainer {
                if deck.spots.isEmpty {
                    HStack(spacing: 10) {
                        Image(systemName: "mappin.and.ellipse")
                            .font(.system(size: 12.5, weight: .semibold))
                            .foregroundStyle(.secondary)

                        Text("Enter Arrange Mode and click Save on any Card to save a reusable Spot.")
                            .font(.system(size: 11.5, weight: .regular, design: .rounded))
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(12)
                } else {
                    VStack(spacing: 0) {
                        ForEach(Array(deck.spots.enumerated()), id: \.element.id) { index, spot in
                            spotRow(spot)
                            if index < deck.spots.count - 1 {
                                rowDivider
                            }
                        }
                    }
                }
            }
        }
    }

    private func spotRow(_ spot: Spot) -> some View {
        HStack(spacing: 9) {
            Image(systemName: "mappin.and.ellipse")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(.secondary)
                .frame(width: 18)

            Text("\(spot.name) · \(ScreenCoordinateConverter.formatCoordinates(spot.point))")
                .font(.system(size: 12, weight: .medium, design: .monospaced))
                .monospacedDigit()
                .foregroundStyle(.primary)
                .lineLimit(1)
                .truncationMode(.tail)

            Spacer(minLength: 8)

            Menu {
                ForEach(MetricKind.allCases) { metric in
                    Button {
                        actions.onSnapCardToSpot(metric, spot.id)
                    } label: {
                        Label("Snap \(metric.title)", systemImage: metric.symbolName)
                    }
                }
            } label: {
                HStack(spacing: 4) {
                    Text("Snap")
                        .font(.system(size: 11, weight: .semibold, design: .rounded))
                    Image(systemName: "chevron.down")
                        .font(.system(size: 8.5, weight: .semibold))
                }
                .foregroundStyle(.primary)
                .padding(.horizontal, 9)
                .padding(.vertical, 4)
                .background(
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(Color.primary.opacity(0.08))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .strokeBorder(Color.primary.opacity(0.12), lineWidth: 0.5)
                )
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .fixedSize()
            .help("Snap a Card to \(spot.name)")

            Button {
                actions.onDeleteSpot(spot.id)
            } label: {
                Image(systemName: "trash")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.secondary)
                    .frame(width: 26, height: 24)
                    .background(
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .fill(Color.primary.opacity(0.055))
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .strokeBorder(Color.primary.opacity(0.10), lineWidth: 0.5)
                    )
            }
            .buttonStyle(.plain)
            .help("Delete \(spot.name)")
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8.5)
    }

    // MARK: - 6. Supervisor Section

    private var supervisorSection: some View {
        let isEnabled = snapshot.supervisorStatus.isEnabled

        return VStack(alignment: .leading, spacing: 8) {
            HStack {
                sectionTitleText("Supervisor")
                Spacer()
                statusPill(
                    text: isEnabled ? "Active" : "Disabled",
                    isEmphasized: isEnabled
                )
            }

            sectionContainer {
                VStack(alignment: .leading, spacing: 0) {
                    toggleRow(
                        title: "Launch at Login & Keep Alive",
                        subtitle: "Manage user LaunchAgent (\(LaunchAgentPlistBuilder.label)) without administrator privileges.",
                        symbolName: "arrow.triangle.2.circlepath",
                        isOn: Binding(
                            get: { snapshot.supervisorStatus.isEnabled },
                            set: { actions.onSetSupervisorEnabled($0) }
                        )
                    )

                    if case .enabled(let executablePath) = snapshot.supervisorStatus {
                        rowDivider

                        VStack(alignment: .leading, spacing: 4) {
                            Text("ACTIVE LAUNCHAGENT EXECUTABLE")
                                .font(.system(size: 9.5, weight: .semibold, design: .rounded))
                                .foregroundStyle(.secondary)
                                .tracking(0.4)

                            Text(executablePath)
                                .font(.system(size: 11, weight: .regular, design: .monospaced))
                                .foregroundStyle(.primary.opacity(0.85))
                                .lineLimit(2)
                                .truncationMode(.middle)
                                .textSelection(.enabled)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 9)
                    }

                    if let errorMessage = snapshot.supervisorError,
                       !errorMessage.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                    {
                        rowDivider

                        HStack(alignment: .top, spacing: 8) {
                            Image(systemName: "exclamationmark.triangle")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(.primary)
                                .padding(.top, 1)

                            Text(errorMessage)
                                .font(.system(size: 11, weight: .regular, design: .rounded))
                                .foregroundStyle(.primary.opacity(0.88))
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 9)
                        .background(Color.primary.opacity(0.06))
                    }
                }
            }
        }
    }

    // MARK: - 7. Footer

    private var footerBar: some View {
        HStack {
            Button {
                actions.onResetLayout()
            } label: {
                Label("Reset Layout", systemImage: "arrow.counterclockwise")
                    .font(.system(size: 12, weight: .medium, design: .rounded))
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(
                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                            .fill(Color.primary.opacity(0.055))
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                            .strokeBorder(Color.primary.opacity(0.10), lineWidth: 0.5)
                    )
            }
            .buttonStyle(.plain)

            Spacer()

            Button {
                actions.onQuit()
            } label: {
                Label("Quit GlassPulse", systemImage: "power")
                    .font(.system(size: 12, weight: .medium, design: .rounded))
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(
                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                            .fill(Color.primary.opacity(0.055))
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                            .strokeBorder(Color.primary.opacity(0.10), lineWidth: 0.5)
                    )
            }
            .buttonStyle(.plain)
        }
    }

    // MARK: - Shared UI Building Blocks

    private func sectionHeader(title: String, detail: String?) -> some View {
        HStack {
            sectionTitleText(title)
            Spacer()
            if let detail {
                Text(detail)
                    .font(.system(size: 10.5, weight: .medium, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.horizontal, 2)
    }

    private func sectionTitleText(_ title: String) -> some View {
        Text(title.uppercased())
            .font(.system(size: 10.5, weight: .semibold, design: .rounded))
            .foregroundStyle(.secondary)
            .tracking(0.6)
    }

    private func sectionContainer<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        content()
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(Color.primary.opacity(0.045))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(Color.primary.opacity(0.10), lineWidth: 0.5)
            )
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    private var rowDivider: some View {
        Divider()
            .opacity(0.24)
            .padding(.leading, 12)
    }

    private func toggleRow(
        title: String,
        subtitle: String,
        symbolName: String,
        isOn: Binding<Bool>
    ) -> some View {
        HStack(spacing: 10) {
            Image(systemName: symbolName)
                .font(.system(size: 12.5, weight: .semibold))
                .foregroundStyle(.secondary)
                .frame(width: 20)

            VStack(alignment: .leading, spacing: 1.5) {
                Text(title)
                    .font(.system(size: 12.5, weight: .medium, design: .rounded))
                    .foregroundStyle(.primary)

                Text(subtitle)
                    .font(.system(size: 11, weight: .regular, design: .rounded))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer(minLength: 8)

            Toggle("", isOn: isOn)
                .labelsHidden()
                .toggleStyle(.switch)
                .controlSize(.small)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
    }

    private func statusPill(text: String, isEmphasized: Bool) -> some View {
        HStack(spacing: 5) {
            Circle()
                .fill(isEmphasized ? Color.primary : Color.secondary.opacity(0.55))
                .frame(width: 5.5, height: 5.5)

            Text(text)
                .font(.system(size: 10.5, weight: .semibold, design: .rounded))
                .foregroundStyle(isEmphasized ? .primary : .secondary)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 3.5)
        .background(
            Capsule(style: .continuous)
                .fill(Color.primary.opacity(isEmphasized ? 0.11 : 0.06))
        )
        .overlay(
            Capsule(style: .continuous)
                .strokeBorder(Color.primary.opacity(isEmphasized ? 0.24 : 0.10), lineWidth: 0.5)
        )
    }

    // MARK: - Sizing & Theme Helpers

    private func cardLayout(for metric: MetricKind) -> CardLayout {
        if let layout = deck.cards[metric] {
            return layout
        }
        return CardLayout(
            metric: metric,
            isVisible: true,
            point: ScreenPoint(x: 24, y: 24, displayID: "main"),
            size: .standard
        )
    }

    private var uniformCardSize: CardSize? {
        let sizes = MetricKind.allCases.map { cardLayout(for: $0).size }
        guard let first = sizes.first else { return nil }
        return sizes.allSatisfy { $0 == first } ? first : nil
    }

    private var referenceCardSize: CardSize {
        if let uniform = uniformCardSize {
            return uniform
        }
        if let firstVisible = MetricKind.allCases.first(where: { cardLayout(for: $0).isVisible }) {
            return cardLayout(for: firstVisible).size
        }
        return cardLayout(for: .cpu).size
    }

    private var selectedTargetCardSize: CardSize {
        switch selectedSizeTarget {
        case .all:
            return referenceCardSize
        case .card(let metric):
            return cardLayout(for: metric).size
        }
    }

    private var sizeSectionCaption: String {
        switch selectedSizeTarget {
        case .all:
            return "Presets and sliders update all Cards live. Choose a specific Card above or corner-resize in Arrange Mode."
        case .card(let metric):
            return "Presets and sliders update the \(metric.title) Card live. You can also corner-resize it in Arrange Mode."
        }
    }

    private func applySizeToSelectedTarget(_ size: CardSize) {
        let clamped = size.clamped()
        switch selectedSizeTarget {
        case .all:
            actions.onResizeAllCards(clamped)
        case .card(let metric):
            actions.onResizeCard(metric, clamped)
        }
    }

    private var activeWidth: Double {
        isDraggingWidth ? draftWidth : selectedTargetCardSize.width
    }

    private var activeHeight: Double {
        isDraggingHeight ? draftHeight : selectedTargetCardSize.height
    }

    private var activeBackgroundOpacity: Double {
        isDraggingBackgroundOpacity ? draftBackgroundOpacity : appearance.backgroundOpacity
    }

    private var activeWindowOpacity: Double {
        isDraggingWindowOpacity ? draftWindowOpacity : appearance.windowOpacity
    }

    private var activeNumberScale: Double {
        isDraggingNumberScale ? draftNumberScale : appearance.numberScale
    }

    private var activeGaugeScale: Double {
        isDraggingGaugeScale ? draftGaugeScale : appearance.gaugeScale
    }

    private var hasNonDefaultScales: Bool {
        abs(activeNumberScale - 1.0) >= 0.005 || abs(activeGaugeScale - 1.0) >= 0.005
    }

    private var livePreviewAppearance: AppearanceSettings {
        AppearanceSettings(
            colorTheme: appearance.colorTheme,
            showGraphs: appearance.showGraphs,
            showSecondaryStats: appearance.showSecondaryStats,
            gaugeStyle: appearance.gaugeStyle,
            backgroundOpacity: activeBackgroundOpacity,
            numberScale: activeNumberScale,
            gaugeScale: activeGaugeScale
        )
    }

    private var livePreviewCardSize: CardSize {
        let appliesActiveSizeDrag =
            (isDraggingWidth || isDraggingHeight)
            && (selectedSizeTarget == .all || selectedSizeTarget == .card(previewMetric))
        if appliesActiveSizeDrag {
            return CardSize(width: activeWidth, height: activeHeight).clamped()
        }
        return cardLayout(for: previewMetric).size.clamped()
    }

    private var appearanceHeaderDetail: String {
        "\(appearance.gaugeStyle.displayName) · \(Self.formatPercent(activeBackgroundOpacity)) · \(activeColorThemeLabel)"
    }

    private func resetScales() {
        isDraggingNumberScale = false
        isDraggingGaugeScale = false
        draftNumberScale = 1.0
        draftGaugeScale = 1.0
        actions.onSetNumberScale(1.0)
        actions.onSetGaugeScale(1.0)
    }

    private func quantizedSliderBinding(
        activeValue: Double,
        draft: Binding<Double>,
        isDragging: Binding<Bool>,
        precision: Double = 100.0,
        clamp: @escaping @MainActor (Double) -> Double,
        commit: @escaping @MainActor (Double) -> Void
    ) -> Binding<Double> {
        Binding(
            get: { activeValue },
            set: { newValue in
                let quantized = clamp((newValue * precision).rounded() / precision)
                let previous = clamp((draft.wrappedValue * precision).rounded() / precision)
                draft.wrappedValue = quantized
                if quantized != previous || !isDragging.wrappedValue {
                    commit(quantized)
                }
            }
        )
    }

    private func sliderEditingHandler(
        isDragging: Binding<Bool>,
        draft: Binding<Double>,
        persistedValue: Double,
        clamp: @escaping @MainActor (Double) -> Double,
        commit: @escaping @MainActor (Double) -> Void
    ) -> (Bool) -> Void {
        { editing in
            isDragging.wrappedValue = editing
            if !editing {
                let finalValue = clamp(draft.wrappedValue)
                if abs(finalValue - persistedValue) >= 0.0005 {
                    commit(finalValue)
                }
            }
        }
    }

    private func previewHistory(for metric: MetricKind) -> [Double] {
        if let realHistory = snapshot.historyByMetric[metric], realHistory.count >= 2 {
            return realHistory
        }

        let current: Double
        switch metric {
        case .cpu:
            current = snapshot.sample.cpu.totalUtilization
        case .memory:
            current = snapshot.sample.memory.utilization
        case .gpu:
            guard snapshot.sample.gpu.isAvailable else { return [] }
            current = snapshot.sample.gpu.deviceUtilization
        case .power:
            if let battery = snapshot.sample.power.batteryPercent {
                current = battery / 100.0
            } else {
                current = snapshot.sample.power.thermalLevel.normalizedLevel
            }
        }

        let clampedCurrent = min(max(current, 0.0), 1.0)
        let count = 28
        return (0..<count).map { index in
            if index == count - 1 {
                return clampedCurrent
            }
            let progress = Double(index) / Double(count - 1)
            let wave = sin(progress * .pi * 2.6 + 0.5) * 0.075 + cos(progress * .pi * 4.2) * 0.03
            let tapered = wave * (1.0 - progress * 0.55)
            return min(max(clampedCurrent + tapered, 0.04), 0.96)
        }
    }

    private static func formatPercent(_ fraction: Double) -> String {
        "\(Int((fraction * 100.0).rounded()))%"
    }

    private var isCustomThemeSelected: Bool {
        if case .custom = appearance.colorTheme {
            return true
        }
        return false
    }

    private var activeColorThemeLabel: String {
        if case .custom(let hex) = appearance.colorTheme {
            return "Custom · \(hex)"
        }
        return appearance.colorTheme.displayName
    }

    private var customHexSubtitle: String {
        if case .custom(let hex) = appearance.colorTheme {
            return hex
        }
        return Self.hexString(from: customColor) ?? "Choose a flat custom color"
    }

    private func swatchColor(for theme: CardColorTheme) -> Color {
        guard let rgb = theme.rgbColor else {
            return Color.primary.opacity(0.65)
        }
        return Color(red: rgb.red, green: rgb.green, blue: rgb.blue)
    }

    private func syncLocalControlsFromSnapshot() {
        draftWidth = selectedTargetCardSize.width
        draftHeight = selectedTargetCardSize.height
        draftBackgroundOpacity = appearance.backgroundOpacity
        draftWindowOpacity = appearance.windowOpacity
        draftNumberScale = appearance.numberScale
        draftGaugeScale = appearance.gaugeScale
        syncCustomColor(from: appearance.colorTheme)
    }

    private func syncCustomColor(from theme: CardColorTheme) {
        if case .custom = theme, let rgb = theme.rgbColor {
            customColor = Color(red: rgb.red, green: rgb.green, blue: rgb.blue)
        }
    }

    private func applyCustomColor(_ color: Color) {
        guard let hex = Self.hexString(from: color) else { return }
        let theme = CardColorTheme.custom(hex: hex).normalized()
        guard appearance.colorTheme != theme else { return }
        actions.onSetColorTheme(theme)
    }

    private static func hexString(from color: Color) -> String? {
        let nsColor = NSColor(color)
        guard let srgb = nsColor.usingColorSpace(.sRGB) ?? nsColor.usingColorSpace(.deviceRGB) else {
            return nil
        }
        let rgb = RGBColor(
            red: Double(srgb.redComponent),
            green: Double(srgb.greenComponent),
            blue: Double(srgb.blueComponent)
        )
        return rgb.hexString
    }

    // MARK: - Telemetry Readout Formatting

    private func compactMetricReadout(for metric: MetricKind) -> String {
        MetricReadoutFormatter.compactReadout(
            for: metric,
            in: snapshot.sample,
            hasReceivedLiveSample: snapshot.hasReceivedLiveSample
        )
    }

    private func secondaryMetricSummary(for metric: MetricKind) -> String {
        guard snapshot.hasReceivedLiveSample else {
            return "Collecting live Telemetry Sample…"
        }
        let sample = snapshot.sample
        switch metric {
        case .cpu:
            let user = Int(sample.cpu.userPercent.rounded())
            let sys = Int(sample.cpu.systemPercent.rounded())
            return "User \(user)% · Sys \(sys)% · \(sample.cpu.coreCount) cores"
        case .memory:
            let used = String(format: "%.1f", sample.memory.usedGB)
            let total = String(format: "%.1f", sample.memory.totalGB)
            return "\(used) / \(total) GB · \(sample.memory.pressure.label)"
        case .gpu:
            guard sample.gpu.isAvailable else {
                return "GPU telemetry unavailable"
            }
            if let renderer = sample.gpu.rendererUtilization, let tiler = sample.gpu.tilerUtilization {
                return "Renderer \(Int((renderer * 100).rounded()))% · Tiler \(Int((tiler * 100).rounded()))%"
            }
            return "Device utilization \(Int(sample.gpu.devicePercent.rounded()))%"
        case .power:
            var parts: [String] = []
            if let watts = sample.power.systemPowerWatts {
                parts.append(String(format: "%.1f W", watts))
            }
            if let temp = sample.power.temperatureCelsius {
                parts.append(String(format: "%.1f°C", temp))
            }
            if let battery = sample.power.batteryPercent {
                let state = sample.power.isCharging ? "Charging" : "Battery"
                parts.append("\(state) \(Int(battery.rounded()))%")
            }
            parts.append(sample.power.thermalLevel.label)
            return parts.joined(separator: " · ")
        }
    }
}
