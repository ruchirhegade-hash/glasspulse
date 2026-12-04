import AppKit
import GlassPulseCore
import Observation
import SwiftUI

/// Immutable value snapshot rendered by `SettingsView` so the Settings Window can
/// update smoothly on every Telemetry Sample without rebuilding SwiftUI view state.
struct SettingsSnapshot: Equatable, Sendable {
    var deck: Deck
    var sample: TelemetrySample
    var hasReceivedLiveSample: Bool
    var isArrangeMode: Bool
    var supervisorStatus: SupervisorStatus
    var supervisorError: String?

    init(
        deck: Deck,
        sample: TelemetrySample,
        hasReceivedLiveSample: Bool = true,
        isArrangeMode: Bool = false,
        supervisorStatus: SupervisorStatus = .disabled,
        supervisorError: String? = nil
    ) {
        self.deck = deck
        self.sample = sample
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
    var onSetShowGraphs: @MainActor @Sendable (Bool) -> Void
    var onSetShowSecondaryStats: @MainActor @Sendable (Bool) -> Void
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
        onSetShowGraphs: @escaping @MainActor @Sendable (Bool) -> Void = { _ in },
        onSetShowSecondaryStats: @escaping @MainActor @Sendable (Bool) -> Void = { _ in },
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
        self.onSetShowGraphs = onSetShowGraphs
        self.onSetShowSecondaryStats = onSetShowSecondaryStats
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

    @Bindable var viewModel: SettingsViewModel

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
                .padding(.horizontal, 22)
                .padding(.top, 14)
                .padding(.bottom, 22)
            }

            Divider()
                .opacity(0.28)

            footerBar
                .padding(.horizontal, 22)
                .padding(.vertical, 12)
        }
        .frame(minWidth: 500, idealWidth: 580, maxWidth: .infinity, minHeight: 520, idealHeight: 660, maxHeight: .infinity)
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
            HStack(spacing: 8) {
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
            sectionHeader(title: "Appearance", detail: activeColorThemeLabel)

            sectionContainer {
                VStack(alignment: .leading, spacing: 0) {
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
                            columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 6),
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
                step: 1,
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
