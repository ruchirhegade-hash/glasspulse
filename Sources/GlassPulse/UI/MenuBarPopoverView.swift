import AppKit
import GlassPulseCore
import SwiftUI

/// Compact frosted-glass Menu Bar popover offering live readouts across all four Metric Kinds,
/// Arrange Mode and Float on Top toggles, per-Card visibility controls with inline Screen Points,
/// saved Spot management, Reset Layout, and Quit.
struct MenuBarPopoverView: View {
    let controller: GlassPulseController
    let onQuit: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            headerSection
            liveReadoutStrip
            modeControlsSection
            cardsSection
            spotsSection
            Divider()
                .opacity(0.35)
            footerSection
        }
        .padding(14)
        .frame(width: 316)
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
                .foregroundStyle(MetricKind.cpu.primaryAccentColor)

            Text("GlassPulse")
                .font(.system(size: 13.5, weight: .semibold, design: .rounded))
                .foregroundStyle(.primary)

            Spacer()

            if controller.isArrangeMode {
                Text("Arrange Mode")
                    .font(.system(size: 10, weight: .semibold, design: .rounded))
                    .foregroundStyle(MetricKind.cpu.primaryAccentColor)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 2.5)
                    .background(
                        Capsule(style: .continuous)
                            .fill(MetricKind.cpu.primaryAccentColor.opacity(0.16))
                    )
                    .overlay(
                        Capsule(style: .continuous)
                            .strokeBorder(MetricKind.cpu.primaryAccentColor.opacity(0.35), lineWidth: 0.5)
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
                            .foregroundStyle(metric.primaryAccentColor)
                        Text(metric.shortTitle)
                            .font(.system(size: 9.5, weight: .medium, design: .rounded))
                            .foregroundStyle(.secondary)
                    }

                    Text(compactMetricReadout(for: metric))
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
                        .fill(Color.primary.opacity(0.06))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .strokeBorder(Color.white.opacity(0.10), lineWidth: 0.5)
                )
            }
        }
    }

    // MARK: - Arrange Mode & Float on Top

    private var modeControlsSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Button {
                controller.toggleArrangeMode()
            } label: {
                HStack(spacing: 7) {
                    Image(
                        systemName: controller.isArrangeMode
                            ? "checkmark.circle.fill"
                            : "arrow.up.and.down.and.arrow.left.and.right"
                    )
                    .font(.system(size: 12, weight: .semibold))

                    Text(controller.isArrangeMode ? "Done Arranging" : "Arrange Mode")
                        .font(.system(size: 12, weight: .semibold, design: .rounded))

                    Spacer()

                    Text(controller.isArrangeMode ? "Esc" : "⌘⇧A")
                        .font(.system(size: 10, weight: .medium, design: .rounded))
                        .opacity(0.8)
                }
                .foregroundStyle(controller.isArrangeMode ? Color.white : Color.primary)
                .padding(.horizontal, 11)
                .padding(.vertical, 8)
                .frame(maxWidth: .infinity)
                .background(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(
                            controller.isArrangeMode
                                ? AnyShapeStyle(
                                    LinearGradient(
                                        colors: MetricKind.cpu.gradientColors,
                                        startPoint: .leading,
                                        endPoint: .trailing
                                    )
                                )
                                : AnyShapeStyle(Color.primary.opacity(0.09))
                        )
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .strokeBorder(
                            controller.isArrangeMode
                                ? Color.white.opacity(0.28)
                                : Color.white.opacity(0.12),
                            lineWidth: 0.6
                        )
                )
            }
            .buttonStyle(.plain)
            .keyboardShortcut("a", modifiers: [.command, .shift])

            if controller.isArrangeMode {
                Text("Drag any Card on desktop · click Done when finished")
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
            .padding(.vertical, 7)
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(Color.primary.opacity(0.05))
            )
        }
    }

    // MARK: - Cards Section

    private var cardsSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            sectionTitle("Cards")

            VStack(spacing: 4) {
                ForEach(MetricKind.allCases) { metric in
                    let isVisible = controller.isCardVisible(metric)
                    HStack(spacing: 8) {
                        Image(systemName: metric.symbolName)
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(isVisible ? metric.primaryAccentColor : Color.secondary)
                            .frame(width: 16)

                        Text(metric.title)
                            .font(.system(size: 12, weight: .medium, design: .rounded))
                            .foregroundStyle(isVisible ? .primary : .secondary)

                        Spacer(minLength: 4)

                        if isVisible {
                            Text(ScreenCoordinateConverter.formatCoordinates(controller.screenPoint(for: metric)))
                                .font(.system(size: 10, weight: .medium, design: .monospaced))
                                .monospacedDigit()
                                .foregroundStyle(.secondary)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(
                                    RoundedRectangle(cornerRadius: 5, style: .continuous)
                                        .fill(Color.primary.opacity(0.06))
                                )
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
                .frame(maxHeight: 132)
            }
        }
    }

    private func spotRow(_ spot: Spot) -> some View {
        HStack(spacing: 6) {
            Image(systemName: "mappin.and.ellipse")
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(MetricKind.cpu.primaryAccentColor)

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

    private func compactMetricReadout(for metric: MetricKind) -> String {
        guard controller.hasReceivedLiveSample else { return "--" }
        let sample = controller.snapshot.sample
        switch metric {
        case .cpu:
            return "\(Int(sample.cpu.totalPercent.rounded()))%"
        case .memory:
            return "\(Int(sample.memory.percent.rounded()))%"
        case .gpu:
            return sample.gpu.isAvailable ? "\(Int(sample.gpu.devicePercent.rounded()))%" : "N/A"
        case .power:
            if let watts = sample.power.systemPowerWatts {
                return String(format: "%.0fW", watts)
            }
            if let battery = sample.power.batteryPercent {
                return "\(Int(battery.rounded()))%"
            }
            if let temp = sample.power.temperatureCelsius {
                return String(format: "%.0f°C", temp)
            }
            return sample.power.thermalLevel.label
        }
    }
}
