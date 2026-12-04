import GlassPulseCore
import SwiftUI

/// Cohesive accent palette and iconography for each GlassPulse Metric Kind.
extension MetricKind {
    var gradientColors: [Color] {
        switch self {
        case .cpu:
            [
                Color(red: 0.22, green: 0.80, blue: 0.98),
                Color(red: 0.34, green: 0.56, blue: 1.00),
            ]
        case .memory:
            [
                Color(red: 0.45, green: 0.50, blue: 1.00),
                Color(red: 0.72, green: 0.44, blue: 0.99),
            ]
        case .gpu:
            [
                Color(red: 0.20, green: 0.88, blue: 0.68),
                Color(red: 0.14, green: 0.72, blue: 0.84),
            ]
        case .power:
            [
                Color(red: 1.00, green: 0.74, blue: 0.28),
                Color(red: 0.99, green: 0.43, blue: 0.36),
            ]
        }
    }

    var primaryAccentColor: Color {
        gradientColors[0]
    }

    var secondaryAccentColor: Color {
        gradientColors[1]
    }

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

/// Minimal frosted-glass circular progress ring with a smooth metric gradient
/// and centered crisp monospaced value label.
struct MetricRingView: View {
    let progress: Double
    let valueText: String
    let gradientColors: [Color]
    var diameter: CGFloat = 52
    var lineWidth: CGFloat = 5
    var isDimmed: Bool = false

    init(
        progress: Double,
        valueText: String,
        metric: MetricKind,
        diameter: CGFloat = 52,
        lineWidth: CGFloat = 5,
        isDimmed: Bool = false
    ) {
        self.progress = progress
        self.valueText = valueText
        self.gradientColors = metric.gradientColors
        self.diameter = diameter
        self.lineWidth = lineWidth
        self.isDimmed = isDimmed
    }

    init(
        progress: Double,
        valueText: String,
        gradientColors: [Color],
        diameter: CGFloat = 52,
        lineWidth: CGFloat = 5,
        isDimmed: Bool = false
    ) {
        self.progress = progress
        self.valueText = valueText
        self.gradientColors = gradientColors.isEmpty ? [.accentColor] : gradientColors
        self.diameter = diameter
        self.lineWidth = lineWidth
        self.isDimmed = isDimmed
    }

    private var clampedProgress: Double {
        guard progress.isFinite else { return 0 }
        return min(max(progress, 0.0), 1.0)
    }

    private var strokeGradient: LinearGradient {
        LinearGradient(
            colors: gradientColors,
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }

    var body: some View {
        ZStack {
            // Subtle frosted track
            Circle()
                .stroke(
                    Color.primary.opacity(0.11),
                    style: StrokeStyle(lineWidth: lineWidth)
                )

            // Faint inner specular hairline
            Circle()
                .stroke(
                    Color.white.opacity(0.08),
                    lineWidth: 0.5
                )
                .padding(lineWidth * 0.5)

            // Ambient soft glow under active arc
            if !isDimmed, clampedProgress > 0.01 {
                Circle()
                    .trim(from: 0, to: clampedProgress)
                    .stroke(
                        strokeGradient,
                        style: StrokeStyle(lineWidth: lineWidth, lineCap: .round)
                    )
                    .rotationEffect(.degrees(-90))
                    .blur(radius: 3.5)
                    .opacity(0.38)
            }

            // Primary progress arc
            if !isDimmed, clampedProgress > 0.001 {
                Circle()
                    .trim(from: 0, to: clampedProgress)
                    .stroke(
                        strokeGradient,
                        style: StrokeStyle(lineWidth: lineWidth, lineCap: .round)
                    )
                    .rotationEffect(.degrees(-90))
            }

            // Centered crisp monospaced value label
            Text(valueText)
                .font(.system(size: diameter * 0.245, weight: .semibold, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(isDimmed ? Color.secondary : Color.primary)
                .lineLimit(1)
                .minimumScaleFactor(0.65)
                .contentTransition(.numericText())
                .padding(.horizontal, lineWidth + 2)
        }
        .frame(width: diameter, height: diameter)
        .animation(.easeInOut(duration: 0.45), value: clampedProgress)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(valueText)
    }
}
