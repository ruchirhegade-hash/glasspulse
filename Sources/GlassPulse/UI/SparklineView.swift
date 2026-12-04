import GlassPulseCore
import SwiftUI

/// Smooth rolling 60-sample sparkline rendered with `Canvas`, featuring a soft area
/// fill gradient underneath and a subtle peak dot on the newest sample.
/// Safely handles empty and single-sample arrays without division-by-zero or NaN coordinates.
struct SparklineView: View {
    let values: [Double]
    let colors: [Color]
    var capacity: Int = 60

    init(
        values: [Double],
        metric: MetricKind,
        capacity: Int = 60
    ) {
        self.values = values
        self.colors = metric.gradientColors
        self.capacity = max(capacity, 2)
    }

    init(
        values: [Double],
        colors: [Color],
        capacity: Int = 60
    ) {
        self.values = values
        self.colors = colors.isEmpty ? [.accentColor] : colors
        self.capacity = max(capacity, 2)
    }

    private var sanitizedValues: [Double] {
        values.map { raw in
            guard raw.isFinite else { return 0.0 }
            return min(max(raw, 0.0), 1.0)
        }
    }

    var body: some View {
        Canvas { context, size in
            guard size.width > 2, size.height > 2 else { return }

            let topInset: CGFloat = 5
            let bottomInset: CGFloat = 3
            let horizontalInset: CGFloat = 4
            let usableWidth = max(size.width - horizontalInset * 2, 1)
            let usableHeight = max(size.height - topInset - bottomInset, 1)
            let baselineY = size.height - bottomInset
            let midY = topInset + usableHeight * 0.5

            // Subtle reference hairlines (50% guide and baseline)
            var guidePath = Path()
            guidePath.move(to: CGPoint(x: horizontalInset, y: midY))
            guidePath.addLine(to: CGPoint(x: size.width - horizontalInset, y: midY))
            context.stroke(
                guidePath,
                with: .color(Color.primary.opacity(0.055)),
                style: StrokeStyle(lineWidth: 0.5, dash: [2.5, 3.5])
            )

            var baselinePath = Path()
            baselinePath.move(to: CGPoint(x: horizontalInset, y: baselineY))
            baselinePath.addLine(to: CGPoint(x: size.width - horizontalInset, y: baselineY))
            context.stroke(
                baselinePath,
                with: .color(Color.primary.opacity(0.08)),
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

            let primaryColor = colors[0]
            let secondaryColor = colors.last ?? primaryColor

            if points.count >= 2 {
                let linePath = Self.smoothedPath(through: points)

                // Area fill path closed cleanly to the baseline
                var areaPath = linePath
                if let last = points.last, let first = points.first {
                    areaPath.addLine(to: CGPoint(x: last.x, y: baselineY))
                    areaPath.addLine(to: CGPoint(x: first.x, y: baselineY))
                    areaPath.closeSubpath()
                }

                context.fill(
                    areaPath,
                    with: .linearGradient(
                        Gradient(colors: [
                            primaryColor.opacity(0.30),
                            secondaryColor.opacity(0.10),
                            secondaryColor.opacity(0.0),
                        ]),
                        startPoint: CGPoint(x: size.width * 0.5, y: topInset),
                        endPoint: CGPoint(x: size.width * 0.5, y: baselineY)
                    )
                )

                // Crisp gradient stroke
                context.stroke(
                    linePath,
                    with: .linearGradient(
                        Gradient(colors: colors),
                        startPoint: CGPoint(x: horizontalInset, y: midY),
                        endPoint: CGPoint(x: size.width - horizontalInset, y: midY)
                    ),
                    style: StrokeStyle(lineWidth: 1.6, lineCap: .round, lineJoin: .round)
                )
            }

            // Subtle peak dot on newest sample (works for both 1-point and multi-point series)
            if let newest = points.last {
                let haloRadius: CGFloat = 4.5
                let haloRect = CGRect(
                    x: newest.x - haloRadius,
                    y: newest.y - haloRadius,
                    width: haloRadius * 2,
                    height: haloRadius * 2
                )
                context.fill(
                    Path(ellipseIn: haloRect),
                    with: .color(primaryColor.opacity(0.32))
                )

                let dotRadius: CGFloat = 2.1
                let dotRect = CGRect(
                    x: newest.x - dotRadius,
                    y: newest.y - dotRadius,
                    width: dotRadius * 2,
                    height: dotRadius * 2
                )
                context.fill(
                    Path(ellipseIn: dotRect),
                    with: .color(Color.white.opacity(0.95))
                )
                context.stroke(
                    Path(ellipseIn: dotRect),
                    with: .color(primaryColor),
                    lineWidth: 1.0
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
