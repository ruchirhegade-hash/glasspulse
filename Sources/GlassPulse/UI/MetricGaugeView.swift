import GlassPulseCore
import SwiftUI

/// Renders all five flat, glow-free Gauge Styles (`ring`, `bar`, `arc`, `segmented`, `numberOnly`)
/// sized strictly by `CardVisualGeometry` and styled by `CardPalette`.
struct MetricGaugeView<Accessory: View>: View {
    private static var arcSpanFraction: Double { 240.0 / 360.0 }

    let style: GlassPulseCore.GaugeStyle
    let progress: Double
    let valueText: String
    let palette: CardPalette
    let geometry: CardVisualGeometry
    let isCompact: Bool
    let isDimmed: Bool

    private let hasAccessory: Bool
    private let accessory: Accessory

    init(
        style: GlassPulseCore.GaugeStyle,
        progress: Double,
        valueText: String,
        palette: CardPalette = .monochrome,
        geometry: CardVisualGeometry,
        isCompact: Bool = false,
        isDimmed: Bool = false,
        @ViewBuilder accessory: () -> Accessory
    ) {
        self.style = style
        self.progress = progress
        self.valueText = valueText
        self.palette = palette
        self.geometry = geometry
        self.isCompact = isCompact
        self.isDimmed = isDimmed
        self.hasAccessory = Accessory.self != EmptyView.self
        self.accessory = accessory()
    }

    private var clampedProgress: Double {
        guard progress.isFinite else { return 0 }
        return min(max(progress, 0.0), 1.0)
    }

    var body: some View {
        switch style {
        case .ring:
            MetricRingView(
                progress: clampedProgress,
                valueText: valueText,
                palette: palette,
                diameter: CGFloat(geometry.radialDiameter),
                lineWidth: CGFloat(geometry.radialLineWidth),
                fontSize: CGFloat(geometry.primaryNumberFontSize),
                isDimmed: isDimmed
            )

        case .arc:
            arcGauge

        case .bar:
            barGauge

        case .segmented:
            segmentedGauge

        case .numberOnly:
            numberOnlyGauge
        }
    }

    // MARK: - Open 240° Arc Gauge

    private var arcGauge: some View {
        let diameter = CGFloat(geometry.radialDiameter)
        let lineWidth = CGFloat(geometry.radialLineWidth)
        let fontSize = CGFloat(geometry.primaryNumberFontSize)

        return ZStack {
            // Subtle frosted 240-degree track with symmetric bottom opening
            Circle()
                .trim(from: 0, to: Self.arcSpanFraction)
                .stroke(
                    palette.ringTrack,
                    style: StrokeStyle(lineWidth: lineWidth, lineCap: .round)
                )
                .rotationEffect(.degrees(150))
                .padding(lineWidth * 0.5)

            // Crisp flat progress arc (zero glow, zero blur)
            if !isDimmed, clampedProgress > 0.001 {
                Circle()
                    .trim(from: 0, to: Self.arcSpanFraction * clampedProgress)
                    .stroke(
                        palette.ringStroke,
                        style: StrokeStyle(lineWidth: lineWidth, lineCap: .round)
                    )
                    .rotationEffect(.degrees(150))
                    .padding(lineWidth * 0.5)
            }

            // Centered crisp monospaced value label
            Text(valueText)
                .font(.system(size: fontSize, weight: .semibold, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(isDimmed ? palette.secondaryForeground : palette.foreground)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .contentTransition(.numericText())
                .padding(.horizontal, lineWidth + 2)
                .offset(y: diameter * 0.03)
        }
        .frame(width: diameter, height: diameter)
        .animation(.easeInOut(duration: 0.45), value: clampedProgress)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(valueText)
    }

    // MARK: - Horizontal Bar Gauge

    private var barGauge: some View {
        let barHeight = CGFloat(geometry.barHeight)
        let innerGap = CGFloat(max(2.0, geometry.sectionSpacing * 0.6))

        return VStack(alignment: .leading, spacing: innerGap) {
            linearReadoutRow

            GeometryReader { proxy in
                let trackWidth = max(0, proxy.size.width)
                let fillWidth: CGFloat = if !isDimmed, clampedProgress > 0.001, trackWidth > 0 {
                    min(trackWidth, max(barHeight, trackWidth * CGFloat(clampedProgress)))
                } else {
                    0
                }

                ZStack(alignment: .leading) {
                    Capsule(style: .continuous)
                        .fill(palette.ringTrack)

                    if fillWidth > 0 {
                        Capsule(style: .continuous)
                            .fill(palette.primaryAccent)
                            .frame(width: fillWidth)
                    }
                }
            }
            .frame(maxWidth: .infinity)
            .frame(height: barHeight)
            .animation(.easeInOut(duration: 0.45), value: clampedProgress)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(valueText)
    }

    // MARK: - Segmented Hardware Tick Gauge

    private var segmentedGauge: some View {
        let tickCount = max(2, geometry.segmentedTickCount)
        let tickHeight = CGFloat(geometry.segmentedHeight)
        let innerGap = CGFloat(max(2.0, geometry.sectionSpacing * 0.6))
        let tickSpacing: CGFloat = isCompact ? 2.5 : (tickCount >= 14 ? 2.5 : 3.5)
        let tickCornerRadius = min(2.5, tickHeight * 0.22)
        let filledCount: Int = if isDimmed || clampedProgress <= 0.001 {
            0
        } else {
            max(1, min(tickCount, Int((clampedProgress * Double(tickCount)).rounded())))
        }

        return VStack(alignment: .leading, spacing: innerGap) {
            linearReadoutRow

            HStack(spacing: tickSpacing) {
                ForEach(0..<tickCount, id: \.self) { index in
                    RoundedRectangle(cornerRadius: tickCornerRadius, style: .continuous)
                        .fill(index < filledCount ? palette.primaryAccent : palette.ringTrack)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
            .frame(maxWidth: .infinity)
            .frame(height: tickHeight)
            .animation(.easeInOut(duration: 0.35), value: filledCount)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(valueText)
    }

    // MARK: - Number Only Hero Readout

    private var numberOnlyGauge: some View {
        Text(valueText)
            .font(.system(size: CGFloat(geometry.primaryNumberFontSize), weight: .semibold, design: .rounded))
            .monospacedDigit()
            .foregroundStyle(isDimmed ? palette.secondaryForeground : palette.foreground)
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .contentTransition(.numericText())
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(valueText)
    }

    // MARK: - Shared Linear Value Row

    private var linearReadoutRow: some View {
        HStack(alignment: .center, spacing: isCompact ? 6 : 10) {
            Text(valueText)
                .font(.system(size: CGFloat(geometry.primaryNumberFontSize), weight: .semibold, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(isDimmed ? palette.secondaryForeground : palette.foreground)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .contentTransition(.numericText())
                .layoutPriority(1)

            if hasAccessory {
                Spacer(minLength: 4)
                accessory
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

extension MetricGaugeView where Accessory == EmptyView {
    init(
        style: GlassPulseCore.GaugeStyle,
        progress: Double,
        valueText: String,
        palette: CardPalette = .monochrome,
        geometry: CardVisualGeometry,
        isCompact: Bool = false,
        isDimmed: Bool = false
    ) {
        self.init(
            style: style,
            progress: progress,
            valueText: valueText,
            palette: palette,
            geometry: geometry,
            isCompact: isCompact,
            isDimmed: isDimmed,
            accessory: { EmptyView() }
        )
    }
}
