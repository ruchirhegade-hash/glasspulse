import GlassPulseCore
import SwiftUI

/// Flat, glow-free visual palette for frosted-glass desktop Cards derived solely from
/// the Deck's `CardColorTheme`. Defaults to pure neutral monochrome white/graphite inks
/// with zero color and zero glow.
struct CardPalette: Equatable, Sendable {
    let theme: CardColorTheme
    let isMonochrome: Bool

    let foreground: Color
    let secondaryForeground: Color
    let tertiaryForeground: Color
    let accent: Color

    let ringStroke: Color
    let ringTrack: Color

    let sparklineStroke: Color
    let sparklineFill: Color
    let sparklineDotFill: Color
    let sparklineDotStroke: Color

    let border: Color
    let arrangeBorder: Color

    let badgeForeground: Color
    let badgeFill: Color
    let badgeBorder: Color

    let controlFill: Color
    let controlAccentFill: Color
    let controlAccentBorder: Color

    let resizeGrip: Color
    let resizeGripActive: Color

    static let monochrome = CardPalette(theme: .monochrome)

    init(theme: CardColorTheme = .monochrome) {
        let normalized = theme.normalized()
        self.theme = normalized

        if let rgb = normalized.rgbColor {
            let tint = Color(red: rgb.red, green: rgb.green, blue: rgb.blue)
            self.isMonochrome = false
            self.foreground = Color.white.opacity(0.94)
            self.secondaryForeground = Color.white.opacity(0.64)
            self.tertiaryForeground = Color.white.opacity(0.44)
            self.accent = tint

            self.ringStroke = tint
            self.ringTrack = Color.white.opacity(0.14)

            self.sparklineStroke = tint
            self.sparklineFill = tint.opacity(0.14)
            self.sparklineDotFill = Color.white.opacity(0.95)
            self.sparklineDotStroke = tint

            self.border = tint.opacity(0.28)
            self.arrangeBorder = tint.opacity(0.74)

            self.badgeForeground = tint
            self.badgeFill = tint.opacity(0.14)
            self.badgeBorder = tint.opacity(0.28)

            self.controlFill = Color.white.opacity(0.11)
            self.controlAccentFill = tint.opacity(0.20)
            self.controlAccentBorder = tint.opacity(0.42)

            self.resizeGrip = tint.opacity(0.65)
            self.resizeGripActive = tint.opacity(0.95)
        } else {
            self.isMonochrome = true
            self.foreground = Color.white.opacity(0.92)
            self.secondaryForeground = Color.white.opacity(0.62)
            self.tertiaryForeground = Color.white.opacity(0.42)
            self.accent = Color.white.opacity(0.88)

            self.ringStroke = Color.white.opacity(0.88)
            self.ringTrack = Color.white.opacity(0.14)

            self.sparklineStroke = Color.white.opacity(0.82)
            self.sparklineFill = Color.white.opacity(0.12)
            self.sparklineDotFill = Color.white.opacity(0.94)
            self.sparklineDotStroke = Color.white.opacity(0.70)

            self.border = Color.white.opacity(0.18)
            self.arrangeBorder = Color.white.opacity(0.55)

            self.badgeForeground = Color.white.opacity(0.82)
            self.badgeFill = Color.white.opacity(0.10)
            self.badgeBorder = Color.white.opacity(0.16)

            self.controlFill = Color.white.opacity(0.11)
            self.controlAccentFill = Color.white.opacity(0.18)
            self.controlAccentBorder = Color.white.opacity(0.32)

            self.resizeGrip = Color.white.opacity(0.52)
            self.resizeGripActive = Color.white.opacity(0.90)
        }
    }
}

/// Iconography and neutral monochrome compatibility shims for each GlassPulse Metric Kind.
extension MetricKind {
    var symbolName: String {
        switch self {
        case .cpu:
            "cpu"
        case .memory:
            "memorychip"
        case .gpu:
            "square.3.layers.3d"
        case .power:
            "bolt.fill"
        }
    }

    /// Neutral monochrome ink retained for existing Menu Bar call sites until updated.
    var primaryAccentColor: Color {
        Color.primary.opacity(0.86)
    }

    /// Neutral monochrome secondary ink retained for compatibility.
    var secondaryAccentColor: Color {
        Color.primary.opacity(0.62)
    }

    /// Flat neutral graphite pair retained for existing Menu Bar call sites until updated.
    var gradientColors: [Color] {
        [Color(white: 0.30), Color(white: 0.24)]
    }
}

/// Minimal frosted-glass circular progress ring with flat, glow-free monochrome or
/// matte-tinted stroke and centered crisp monospaced value label.
struct MetricRingView: View {
    let progress: Double
    let valueText: String
    let palette: CardPalette
    var diameter: CGFloat = 52
    var lineWidth: CGFloat = 5
    var isDimmed: Bool = false

    init(
        progress: Double,
        valueText: String,
        palette: CardPalette = .monochrome,
        diameter: CGFloat = 52,
        lineWidth: CGFloat = 5,
        isDimmed: Bool = false
    ) {
        self.progress = progress
        self.valueText = valueText
        self.palette = palette
        self.diameter = diameter
        self.lineWidth = lineWidth
        self.isDimmed = isDimmed
    }

    init(
        progress: Double,
        valueText: String,
        metric _: MetricKind,
        palette: CardPalette = .monochrome,
        diameter: CGFloat = 52,
        lineWidth: CGFloat = 5,
        isDimmed: Bool = false
    ) {
        self.init(
            progress: progress,
            valueText: valueText,
            palette: palette,
            diameter: diameter,
            lineWidth: lineWidth,
            isDimmed: isDimmed
        )
    }

    private var clampedProgress: Double {
        guard progress.isFinite else { return 0 }
        return min(max(progress, 0.0), 1.0)
    }

    var body: some View {
        ZStack {
            // Subtle frosted track
            Circle()
                .stroke(
                    palette.ringTrack,
                    style: StrokeStyle(lineWidth: lineWidth)
                )

            // Crisp flat progress arc (zero glow, zero blur)
            if !isDimmed, clampedProgress > 0.001 {
                Circle()
                    .trim(from: 0, to: clampedProgress)
                    .stroke(
                        palette.ringStroke,
                        style: StrokeStyle(lineWidth: lineWidth, lineCap: .round)
                    )
                    .rotationEffect(.degrees(-90))
            }

            // Centered crisp monospaced value label
            Text(valueText)
                .font(.system(size: max(9, diameter * 0.255), weight: .semibold, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(isDimmed ? palette.secondaryForeground : palette.foreground)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .contentTransition(.numericText())
                .padding(.horizontal, lineWidth + 2)
        }
        .frame(width: diameter, height: diameter)
        .animation(.easeInOut(duration: 0.45), value: clampedProgress)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(valueText)
    }
}
