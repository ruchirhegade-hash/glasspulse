import Foundation

/// Rolling chronological history buffer of normalized (`0...1`) sparkline values per Metric Kind.
public struct TelemetryHistory: Equatable, Hashable, Sendable {
    public let capacity: Int
    private var buffers: [MetricKind: [Double]]

    public init(capacity: Int = 60) {
        self.capacity = max(capacity, 1)
        self.buffers = [:]
    }

    /// Appends a single normalized value (clamped to `0...1`) for the given Metric Kind.
    public mutating func record(_ value: Double, for metric: MetricKind) {
        let clamped = min(max(value.isFinite ? value : 0.0, 0.0), 1.0)
        var series = buffers[metric, default: []]
        series.append(clamped)
        if series.count > capacity {
            series.removeFirst(series.count - capacity)
        }
        buffers[metric] = series
    }

    /// Appends normalized values from a `TelemetrySample` across all four Metric Kinds.
    public mutating func record(_ sample: TelemetrySample) {
        for metric in MetricKind.allCases {
            record(sample.normalizedValue(for: metric), for: metric)
        }
    }

    /// Returns up to `capacity` normalized values in chronological order (oldest to newest).
    public func values(for metric: MetricKind) -> [Double] {
        buffers[metric] ?? []
    }

    public mutating func reset() {
        buffers.removeAll()
    }
}
