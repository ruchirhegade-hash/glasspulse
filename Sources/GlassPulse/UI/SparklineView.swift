import GlassPulseCore
import SwiftUI

/// Smooth rolling 60-sample sparkline rendered with `Canvas`, using a flat glow-free
/// monochrome or matte-tinted stroke, subtle flat area tint, and crisp newest-sample dot.
/// Safely handles empty and single-sample arrays without division-by-zero or NaN coordinates.
struct SparklineView: View {
    let values: [Double]
    let palette: CardPalette
    var capacity: Int = 60

    init(
        values: [Double],
        palette: CardPalette = .monochrome,
        capacity: Int = 60
    ) {
        self.values = values
        self.palette = palette
        self.capacity = max(capacity, 2)
    }

    init(
        values: [Double],
        metric _: MetricKind,
        palette: CardPalette = .monochrome,
        capacity: Int = 60
    ) {
        self.init(values: values, palette: palette, capacity: capacity)
    }

    private var sanitizedValues: [Double] {
        values.map { raw in
            guard raw.isFinite else { return 0.0 }
            return min(max(raw, 0.0), 1.0)
        }
    }

    var body: some View {
        Canvas { context, size in
            guard size.width > 4, size.height > 4 else { return }

            let isCompact = size.height < 26
            let topInset: CGFloat = isCompact ? 3 : 5
            let bottomInset: CGFloat = isCompact ? 2 : 3
            let horizontalInset: CGFloat = 3
            let usableWidth = max(size.width - horizontalInset * 2, 1)
            let usableHeight = max(size.height - topInset - bottomInset, 1)
            let baselineY = size.height - bottomInset
            let midY = topInset + usableHeight * 0.5

            // Subtle neutral reference hairlines (50% guide and baseline)
            if !isCompact {
                var guidePath = Path()
                guidePath.move(to: CGPoint(x: horizontalInset, y: midY))
                guidePath.addLine(to: CGPoint(x: size.width - horizontalInset, y: midY))
                context.stroke(
                    guidePath,
                    with: .color(Color.white.opacity(0.06)),
                    style: StrokeStyle(lineWidth: 0.5, dash: [2.5, 3.5])
                )
            }

            var baselinePath = Path()
            baselinePath.move(to: CGPoint(x: horizontalInset, y: baselineY))
            baselinePath.addLine(to: CGPoint(x: size.width - horizontalInset, y: baselineY))
            context.stroke(
                baselinePath,
                with: .color(Color.white.opacity(0.10)),
                lineWidth: 0.5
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

                // Flat subtle area fill closed cleanly to the baseline (zero glow, zero rainbow gradient)
                var areaPath = linePath
                if let last = points.last, let first = points.first {
                    areaPath.addLine(to: CGPoint(x: last.x, y: baselineY))
                    areaPath.addLine(to: CGPoint(x: first.x, y: baselineY))
                    areaPath.closeSubpath()
                }

                context.fill(areaPath, with: .color(palette.sparklineFill))

                // Crisp flat matte stroke
                context.stroke(
                    linePath,
                    with: .color(palette.sparklineStroke),
                    style: StrokeStyle(
                        lineWidth: isCompact ? 1.25 : 1.5,
                        lineCap: .round,
                        lineJoin: .round
                    )
                )
            }

            // Crisp dot on newest sample (zero glow halo)
            if let newest = points.last {
                let dotRadius: CGFloat = isCompact ? 1.6 : 2.0
                let dotRect = CGRect(
                    x: newest.x - dotRadius,
                    y: newest.y - dotRadius,
                    width: dotRadius * 2,
                    height: dotRadius * 2
                )
                context.fill(
                    Path(ellipseIn: dotRect),
                    with: .color(palette.sparklineDotFill)
                )
                context.stroke(
                    Path(ellipseIn: dotRect),
                    with: .color(palette.sparklineDotStroke),
                    lineWidth: 0.9
                )
            }
        }
        .accessibilityHidden(true)
    }

    /// Constructs a smooth midpoint-quadratic Bezier path guaranteed to remain
    /// within the vertical convex hull of `points` (never overshoots 0...1 bounds).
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
