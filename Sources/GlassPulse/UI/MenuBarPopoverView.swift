import AppKit
import GlassPulseCore
import SwiftUI

/// Compact frosted-glass Menu Bar popover offering live readouts across all four Metric Kinds,
/// Arrange Mode, Float on Top, quick Appearance controls (Graphs, Details, and Gauge Style),
/// per-Card visibility controls with live Screen Points and dimensions, saved Spot management,
/// Open Settings…, Reset Layout, and Quit.
struct MenuBarPopoverView: View {
    let controller: GlassPulseController
    let onOpenMonitor: () -> Void
    let onOpenSettings: () -> Void
    let onQuit: () -> Void

    private var palette: CardPalette {
        CardPalette(theme: controller.deck.appearance.colorTheme)
    }

    private var accentInk: Color {
        palette.isMonochrome ? Color.primary.opacity(0.86) : palette.accent
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 11) {
            headerSection
            windowLaunchBar
            liveReadoutStrip
            modeControlsSection
            cardsSection
            spotsSection
            Divider()
                .opacity(0.32)
            footerSection
        }
        .padding(14)
        .frame(width: 336)
        .background(
            VisualEffectBlurView(
                material: .popover,
                blendingMode: .behindWindow,
                state: .active
            )
        )
    }

    // MARK: - Header

    private var headerSection: some View {
        HStack(spacing: 8) {
            Image(systemName: "waveform.path.ecg")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(accentInk)

            Text("GlassPulse")
                .font(.system(size: 13.5, weight: .semibold, design: .rounded))
                .foregroundStyle(.primary)

            Spacer()

            if controller.isArrangeMode {
                Text("Arrange Mode")
                    .font(.system(size: 10, weight: .semibold, design: .rounded))
                    .foregroundStyle(palette.isMonochrome ? Color.primary : palette.accent)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 2.5)
                    .background(
                        Capsule(style: .continuous)
                            .fill(
                                palette.isMonochrome
                                    ? Color.primary.opacity(0.11)
                                    : palette.accent.opacity(0.15)
                            )
                    )
                    .overlay(
                        Capsule(style: .continuous)
                            .strokeBorder(
                                palette.isMonochrome
                                    ? Color.primary.opacity(0.24)
                                    : palette.accent.opacity(0.34),
                                lineWidth: 0.5
                            )
                    )
            } else {
                Text(controller.snapshot.sample.power.thermalLevel.label)
                    .font(.system(size: 10, weight: .medium, design: .rounded))
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 2.5)
                    .background(
                        Capsule(style: .continuous)
                            .fill(Color.primary.opacity(0.07))
                    )
            }
        }
    }

    // MARK: - Live Telemetry Readout Strip

    private var liveReadoutStrip: some View {
        HStack(spacing: 6) {
            ForEach(MetricKind.allCases) { metric in
                VStack(spacing: 3) {
                    HStack(spacing: 3) {
                        Image(systemName: metric.symbolName)
                            .font(.system(size: 9.5, weight: .semibold))
                            .foregroundStyle(palette.isMonochrome ? Color.secondary : palette.accent)
                        Text(metric.shortTitle)
                            .font(.system(size: 9.5, weight: .medium, design: .rounded))
                            .foregroundStyle(.secondary)
                    }

                    Text(
                        MetricReadoutFormatter.compactReadout(
                            for: metric,
                            in: controller.snapshot.sample,
                            hasReceivedLiveSample: controller.hasReceivedLiveSample
                        )
                    )
                        .font(.system(size: 12, weight: .semibold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 7)
                .padding(.horizontal, 4)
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
    }

    // MARK: - Arrange Mode, Float on Top & Quick Appearance Toggles

    private var modeControlsSection: some View {
        let isArrangeActive = controller.isArrangeMode

        return VStack(alignment: .leading, spacing: 7) {
            Button {
                controller.toggleArrangeMode()
            } label: {
                HStack(spacing: 7) {
                    Image(
                        systemName: isArrangeActive
                            ? "checkmark.circle.fill"
                            : "arrow.up.and.down.and.arrow.left.and.right"
                    )
                    .font(.system(size: 12, weight: .semibold))

                    Text(isArrangeActive ? "Done Arranging" : "Arrange Mode")
                        .font(.system(size: 12, weight: .semibold, design: .rounded))

                    Spacer()

                    Text(isArrangeActive ? "Esc" : "⌘⇧A")
                        .font(.system(size: 10, weight: .medium, design: .monospaced))
                        .opacity(0.8)
                }
                .foregroundStyle(arrangeButtonForeground)
                .padding(.horizontal, 11)
                .padding(.vertical, 8)
                .frame(maxWidth: .infinity)
                .background(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(arrangeButtonFill)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .strokeBorder(arrangeButtonBorder, lineWidth: 0.6)
                )
            }
            .buttonStyle(.plain)
            .keyboardShortcut("a", modifiers: [.command, .shift])

            if isArrangeActive {
                Text("Drag or corner-resize any Card on desktop · click Done when finished")
                    .font(.system(size: 10.5, weight: .regular, design: .rounded))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 2)
            }

            HStack {
                Label {
                    Text("Float on Top")
                        .font(.system(size: 12, weight: .medium, design: .rounded))
                } icon: {
                    Image(systemName: "macwindow.on.rectangle")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.secondary)
                }

                Spacer()

                Toggle(
                    "",
                    isOn: Binding(
                        get: { controller.deck.floatOnTop },
                        set: { controller.setFloatOnTop($0) }
                    )
                )
                .labelsHidden()
                .toggleStyle(.switch)
                .controlSize(.small)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6.5)
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(Color.primary.opacity(0.05))
            )

            // Quick compact Appearance toggles for Graphs, Details, and Gauge Style
            HStack(spacing: 6) {
                compactAppearanceToggle(
                    title: "Graphs",
                    symbolName: "chart.xyaxis.line",
                    helpText: "Show or hide sparkline graphs on Cards",
                    isOn: Binding(
                        get: { controller.deck.appearance.showGraphs },
                        set: { controller.setShowGraphs($0) }
                    )
                )

                compactAppearanceToggle(
                    title: "Details",
                    symbolName: "list.bullet.rectangle",
                    helpText: "Show or hide secondary detail stats on Cards",
                    isOn: Binding(
                        get: { controller.deck.appearance.showSecondaryStats },
                        set: { controller.setShowSecondaryStats($0) }
                    )
                )
            }

            compactGaugeStyleControl
            compactMonitorModeControl
        }
    }

    private var compactMonitorModeControl: some View {
        HStack(spacing: 8) {
            Image(systemName: "sidebar.right")
                .font(.system(size: 10.5, weight: .semibold))
                .foregroundStyle(.secondary)

            Text("Monitor Mode")
                .font(.system(size: 11.5, weight: .medium, design: .rounded))
                .foregroundStyle(.primary)

            Spacer(minLength: 4)

            HStack(spacing: 2) {
                ForEach(MonitorDisplayMode.allCases) { mode in
                    let isSelected = controller.deck.appearance.monitorMode == mode
                    Button {
                        controller.setMonitorMode(mode)
                    } label: {
                        Text(mode.displayName)
                            .font(.system(size: 10.5, weight: .semibold, design: .rounded))
                            .foregroundStyle(
                                isSelected
                                    ? Color(nsColor: .windowBackgroundColor)
                                    : .secondary
                            )
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3)
                            .background(
                                RoundedRectangle(cornerRadius: 5, style: .continuous)
                                    .fill(isSelected ? Color.primary : Color.clear)
                            )
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(2)
            .background(
                RoundedRectangle(cornerRadius: 6.5, style: .continuous)
                    .fill(Color.primary.opacity(0.07))
            )
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 6)
        .background(
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .fill(Color.primary.opacity(0.05))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.08), lineWidth: 0.5)
        )
        .help("Switch between Full Monitor dashboard and compact Side Mode (⌘⇧M)")
    }

    private var compactGaugeStyleControl: some View {
        HStack(spacing: 8) {
            Image(systemName: "gauge.with.needle")
                .font(.system(size: 10.5, weight: .semibold))
                .foregroundStyle(.secondary)

            Text("Gauge Style")
                .font(.system(size: 11.5, weight: .medium, design: .rounded))
                .foregroundStyle(.primary)

            Spacer(minLength: 4)

            Menu {
                ForEach(GlassPulseCore.GaugeStyle.allCases) { style in
                    Button {
                        controller.setGaugeStyle(style)
                    } label: {
                        if controller.deck.appearance.gaugeStyle == style {
                            Label(style.displayName, systemImage: "checkmark")
                        } else {
                            Text(style.displayName)
                        }
                    }
                }
            } label: {
                HStack(spacing: 4) {
                    Text(controller.deck.appearance.gaugeStyle.displayName)
                        .font(.system(size: 11, weight: .semibold, design: .rounded))
                        .foregroundStyle(.primary)
                        .lineLimit(1)

                    Image(systemName: "chevron.up.chevron.down")
                        .font(.system(size: 8.5, weight: .semibold))
                        .foregroundStyle(.secondary)
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 3.5)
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
            .help("Choose the Gauge Style for Cards")
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 6)
        .background(
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .fill(Color.primary.opacity(0.05))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.08), lineWidth: 0.5)
        )
    }

    private var arrangeButtonForeground: Color {
        guard controller.isArrangeMode else { return Color.primary }
        return palette.isMonochrome ? Color(nsColor: .windowBackgroundColor) : Color.primary
    }

    private var arrangeButtonFill: Color {
        guard controller.isArrangeMode else { return Color.primary.opacity(0.08) }
        return palette.isMonochrome ? Color.primary : palette.accent.opacity(0.20)
    }

    private var arrangeButtonBorder: Color {
        guard controller.isArrangeMode else { return Color.primary.opacity(0.12) }
        return palette.isMonochrome ? Color.primary.opacity(0.9) : palette.accent.opacity(0.55)
    }

    private func compactAppearanceToggle(
        title: String,
        symbolName: String,
        helpText: String,
        isOn: Binding<Bool>
    ) -> some View {
        HStack(spacing: 6) {
            Image(systemName: symbolName)
                .font(.system(size: 10.5, weight: .semibold))
                .foregroundStyle(
                    isOn.wrappedValue
                        ? (palette.isMonochrome ? Color.primary.opacity(0.85) : palette.accent)
                        : Color.secondary
                )

            Text(title)
                .font(.system(size: 11.5, weight: .medium, design: .rounded))
                .foregroundStyle(.primary)

            Spacer(minLength: 4)

            Toggle("", isOn: isOn)
                .labelsHidden()
                .toggleStyle(.switch)
                .controlSize(.mini)
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 6)
        .frame(maxWidth: .infinity)
        .background(
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .fill(Color.primary.opacity(0.05))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.08), lineWidth: 0.5)
        )
        .help(helpText)
    }

    // MARK: - Cards Section

    private var cardsSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            sectionTitle("Cards")

            VStack(spacing: 4) {
                ForEach(MetricKind.allCases) { metric in
                    let isVisible = controller.isCardVisible(metric)
                    HStack(spacing: 6) {
                        Image(systemName: metric.symbolName)
                            .font(.system(size: 10.5, weight: .semibold))
                            .foregroundStyle(isVisible ? accentInk : Color.secondary)
                            .frame(width: 15)

                        Text(metric.title)
                            .font(.system(size: 11.5, weight: .medium, design: .rounded))
                            .foregroundStyle(isVisible ? .primary : .secondary)
                            .lineLimit(1)
                            .minimumScaleFactor(0.85)

                        Spacer(minLength: 4)

                        if isVisible {
                            HStack(spacing: 4) {
                                Text(ScreenCoordinateConverter.formatCoordinates(controller.screenPoint(for: metric)))
                                    .font(.system(size: 9.5, weight: .medium, design: .monospaced))
                                    .monospacedDigit()
                                    .foregroundStyle(.secondary)
                                    .padding(.horizontal, 5)
                                    .padding(.vertical, 2)
                                    .background(
                                        RoundedRectangle(cornerRadius: 5, style: .continuous)
                                            .fill(Color.primary.opacity(0.06))
                                    )

                                Text(controller.cardSize(for: metric).formattedDimensions)
                                    .font(.system(size: 9.5, weight: .medium, design: .monospaced))
                                    .monospacedDigit()
                                    .foregroundStyle(.secondary)
                                    .padding(.horizontal, 5)
                                    .padding(.vertical, 2)
                                    .background(
                                        RoundedRectangle(cornerRadius: 5, style: .continuous)
                                            .fill(Color.primary.opacity(0.06))
                                    )
                            }
                        } else {
                            Text("Hidden")
                                .font(.system(size: 10, weight: .regular, design: .rounded))
                                .foregroundStyle(.tertiary)
                        }

                        Toggle(
                            "",
                            isOn: Binding(
                                get: { controller.isCardVisible(metric) },
                                set: { controller.setCardVisible(metric, isVisible: $0) }
                            )
                        )
                        .labelsHidden()
                        .toggleStyle(.switch)
                        .controlSize(.mini)
                    }
                    .padding(.horizontal, 9)
                    .padding(.vertical, 6)
                    .background(
                        RoundedRectangle(cornerRadius: 9, style: .continuous)
                            .fill(Color.primary.opacity(0.045))
                    )
                }
            }
        }
    }

    // MARK: - Saved Spots Section

    private var spotsSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                sectionTitle("Saved Spots")
                Spacer()
                if !controller.deck.spots.isEmpty {
                    Text("\(controller.deck.spots.count)")
                        .font(.system(size: 10, weight: .semibold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 1)
                        .background(
                            Capsule(style: .continuous)
                                .fill(Color.primary.opacity(0.07))
                        )
                }
            }

            if controller.deck.spots.isEmpty {
                Text("Enter Arrange Mode and click Save on any Card to save a reusable Spot.")
                    .font(.system(size: 11, weight: .regular, design: .rounded))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 8)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(
                        RoundedRectangle(cornerRadius: 9, style: .continuous)
                            .fill(Color.primary.opacity(0.04))
                    )
            } else {
                ScrollView {
                    VStack(spacing: 4) {
                        ForEach(controller.deck.spots) { spot in
                            spotRow(spot)
                        }
                    }
                }
                .frame(maxHeight: 124)
            }
        }
    }

    private func spotRow(_ spot: Spot) -> some View {
        HStack(spacing: 6) {
            Image(systemName: "mappin.and.ellipse")
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(palette.isMonochrome ? Color.secondary : palette.accent)

            Text("\(spot.name) · \(ScreenCoordinateConverter.formatCoordinates(spot.point))")
                .font(.system(size: 11, weight: .medium, design: .monospaced))
                .monospacedDigit()
                .foregroundStyle(.primary)
                .lineLimit(1)
                .truncationMode(.tail)

            Spacer(minLength: 4)

            Menu {
                ForEach(MetricKind.allCases) { metric in
                    Button {
                        controller.snapCard(metric, toSpotID: spot.id)
                    } label: {
                        Label("Snap \(metric.title)", systemImage: metric.symbolName)
                    }
                }
            } label: {
                Text("Snap")
                    .font(.system(size: 10, weight: .semibold, design: .rounded))
                    .foregroundStyle(.primary.opacity(0.9))
                    .padding(.horizontal, 7)
                    .padding(.vertical, 3)
                    .background(
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .fill(Color.primary.opacity(0.10))
                    )
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .fixedSize()
            .help("Snap a Card to \(spot.name)")

            Button {
                controller.deleteSpot(id: spot.id)
            } label: {
                Image(systemName: "trash")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(.secondary)
                    .frame(width: 22, height: 22)
                    .background(
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .fill(Color.primary.opacity(0.06))
                    )
            }
            .buttonStyle(.plain)
            .help("Delete \(spot.name)")
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 5.5)
        .background(
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .fill(Color.primary.opacity(0.045))
        )
    }

    // MARK: - Open GlassPulse & Settings Actions

    private var windowLaunchBar: some View {
        HStack(spacing: 6) {
            Button {
                onOpenMonitor()
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "waveform.path.ecg")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(accentInk)

                    Text("Open GlassPulse")
                        .font(.system(size: 11.5, weight: .semibold, design: .rounded))
                        .foregroundStyle(.primary)
                        .lineLimit(1)

                    Spacer(minLength: 2)

                    Text("⌘1")
                        .font(.system(size: 9.5, weight: .medium, design: .monospaced))
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 5)
                        .padding(.vertical, 1.5)
                        .background(
                            RoundedRectangle(cornerRadius: 4.5, style: .continuous)
                                .fill(Color.primary.opacity(0.07))
                        )
                }
                .padding(.horizontal, 9)
                .padding(.vertical, 7)
                .frame(maxWidth: .infinity)
                .background(
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .fill(Color.primary.opacity(0.08))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .strokeBorder(Color.primary.opacity(0.14), lineWidth: 0.6)
                )
            }
            .buttonStyle(.plain)
            .keyboardShortcut("1", modifiers: [.command])
            .help("Open the GlassPulse Monitor window")

            Button {
                onOpenSettings()
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: "slider.horizontal.3")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(accentInk)

                    Text("Settings…")
                        .font(.system(size: 11.5, weight: .semibold, design: .rounded))
                        .foregroundStyle(.primary)
                        .lineLimit(1)

                    Text("⌘,")
                        .font(.system(size: 9.5, weight: .medium, design: .monospaced))
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 5)
                        .padding(.vertical, 1.5)
                        .background(
                            RoundedRectangle(cornerRadius: 4.5, style: .continuous)
                                .fill(Color.primary.opacity(0.07))
                        )
                }
                .padding(.horizontal, 9)
                .padding(.vertical, 7)
                .background(
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .fill(Color.primary.opacity(0.06))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .strokeBorder(Color.primary.opacity(0.11), lineWidth: 0.5)
                )
            }
            .buttonStyle(.plain)
            .keyboardShortcut(",", modifiers: [.command])
            .help("Open GlassPulse Settings")
        }
    }

    // MARK: - Footer

    private var footerSection: some View {
        HStack {
            Button {
                controller.resetLayout()
            } label: {
                Label("Reset Layout", systemImage: "arrow.counterclockwise")
                    .font(.system(size: 11.5, weight: .medium, design: .rounded))
                    .foregroundStyle(.secondary)
            }
            .buttonStyle(.plain)

            Spacer()

            Button {
                onQuit()
            } label: {
                Label("Quit GlassPulse", systemImage: "power")
                    .font(.system(size: 11.5, weight: .medium, design: .rounded))
                    .foregroundStyle(.secondary)
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 2)
    }

    // MARK: - Helpers

    private func sectionTitle(_ title: String) -> some View {
        Text(title.uppercased())
            .font(.system(size: 10, weight: .semibold, design: .rounded))
            .foregroundStyle(.secondary)
            .tracking(0.5)
            .padding(.horizontal, 2)
    }
}
