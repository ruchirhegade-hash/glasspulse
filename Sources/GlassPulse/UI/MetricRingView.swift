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

    var primaryAccent: Color {
        accent
    }

    static let monochrome = CardPalette(theme: .monochrome)

    init(theme: CardColorTheme = .monochrome, highContrast: Bool = false) {
        let normalized = theme.normalized()
        self.theme = normalized

        if let rgb = normalized.rgbColor {
            let tint = Color(red: rgb.red, green: rgb.green, blue: rgb.blue)
            self.isMonochrome = false
            self.foreground = highContrast ? Color.white : Color.white.opacity(0.94)
            self.secondaryForeground = Color.white.opacity(highContrast ? 0.84 : 0.64)
            self.tertiaryForeground = Color.white.opacity(highContrast ? 0.64 : 0.44)
            self.accent = tint

            self.ringStroke = tint
            self.ringTrack = Color.white.opacity(highContrast ? 0.24 : 0.14)

            self.sparklineStroke = tint
            self.sparklineFill = tint.opacity(highContrast ? 0.18 : 0.14)
            self.sparklineDotFill = Color.white.opacity(0.98)
            self.sparklineDotStroke = tint

            self.border = tint.opacity(0.28)
            self.arrangeBorder = tint.opacity(0.74)

            self.badgeForeground = tint
            self.badgeFill = tint.opacity(highContrast ? 0.18 : 0.14)
            self.badgeBorder = tint.opacity(highContrast ? 0.36 : 0.28)

            self.controlFill = Color.white.opacity(0.11)
            self.controlAccentFill = tint.opacity(0.20)
            self.controlAccentBorder = tint.opacity(0.42)
        } else {
            self.isMonochrome = true
            self.foreground = highContrast ? Color.white : Color.white.opacity(0.92)
            self.secondaryForeground = Color.white.opacity(highContrast ? 0.84 : 0.62)
            self.tertiaryForeground = Color.white.opacity(highContrast ? 0.64 : 0.42)
            self.accent = Color.white.opacity(highContrast ? 0.98 : 0.88)

            self.ringStroke = Color.white.opacity(highContrast ? 0.98 : 0.88)
            self.ringTrack = Color.white.opacity(highContrast ? 0.24 : 0.14)

            self.sparklineStroke = Color.white.opacity(highContrast ? 0.95 : 0.82)
            self.sparklineFill = Color.white.opacity(highContrast ? 0.16 : 0.12)
            self.sparklineDotFill = Color.white.opacity(highContrast ? 1.0 : 0.94)
            self.sparklineDotStroke = Color.white.opacity(highContrast ? 0.86 : 0.70)

            self.border = Color.white.opacity(0.18)
            self.arrangeBorder = Color.white.opacity(0.55)

            self.badgeForeground = Color.white.opacity(highContrast ? 0.96 : 0.82)
            self.badgeFill = Color.white.opacity(highContrast ? 0.14 : 0.10)
            self.badgeBorder = Color.white.opacity(highContrast ? 0.28 : 0.16)

            self.controlFill = Color.white.opacity(0.11)
            self.controlAccentFill = Color.white.opacity(0.18)
            self.controlAccentBorder = Color.white.opacity(0.32)
        }
    }
}

/// SF Symbol iconography for each GlassPulse Metric Kind.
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
}

/// Minimal frosted-glass circular Ring Gauge with flat, glow-free monochrome or
/// matte-tinted stroke and centered crisp monospaced value label.
struct MetricRingView: View {
    let progress: Double
    let valueText: String
    let palette: CardPalette
    var diameter: CGFloat = 52
    var lineWidth: CGFloat = 5
    var fontSize: CGFloat? = nil
    var isDimmed: Bool = false

    init(
        progress: Double,
        valueText: String,
        palette: CardPalette = .monochrome,
        diameter: CGFloat = 52,
        lineWidth: CGFloat = 5,
        fontSize: CGFloat? = nil,
        isDimmed: Bool = false
    ) {
        self.progress = progress
        self.valueText = valueText
        self.palette = palette
        self.diameter = diameter
        self.lineWidth = lineWidth
        self.fontSize = fontSize
        self.isDimmed = isDimmed
    }

    private var clampedProgress: Double {
        guard progress.isFinite else { return 0 }
        return min(max(progress, 0.0), 1.0)
    }

    private var resolvedFontSize: CGFloat {
        fontSize ?? max(9, diameter * 0.255)
    }

    var body: some View {
        ZStack {
            // Subtle frosted track inset cleanly inside the diameter bounds
            Circle()
                .stroke(
                    palette.ringTrack,
                    style: StrokeStyle(lineWidth: lineWidth)
                )
                .padding(lineWidth * 0.5)

            // Crisp flat progress arc (zero glow, zero blur)
            if !isDimmed, clampedProgress > 0.001 {
                Circle()
                    .trim(from: 0, to: clampedProgress)
                    .stroke(
                        palette.ringStroke,
                        style: StrokeStyle(lineWidth: lineWidth, lineCap: .round)
                    )
                    .rotationEffect(.degrees(-90))
                    .padding(lineWidth * 0.5)
            }

            // Centered crisp monospaced value label
            Text(valueText)
                .font(.system(size: resolvedFontSize, weight: .semibold, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(isDimmed ? palette.secondaryForeground : palette.foreground)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .contentTransition(.numericText())
                .padding(.horizontal, lineWidth + 2)
        }
        .frame(width: diameter, height: diameter)
        .animation(.easeInOut(duration: 0.45), value: clampedProgress)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(valueText)
    }
}
