import Foundation

/// Abstraction over hardware telemetry collection to allow deterministic testing.
public protocol TelemetryProvider: Sendable {
    func sample() -> TelemetrySample
}

/// Combined latest Telemetry Sample and rolling TelemetryHistory delivered by `TelemetryEngine`.
public struct TelemetrySnapshot: Equatable, Hashable, Sendable {
    public let sample: TelemetrySample
    public let history: TelemetryHistory

    public init(sample: TelemetrySample, history: TelemetryHistory) {
        self.sample = sample
        self.history = history
    }
}

/// Coordinates telemetry sampling and maintains the rolling 60-sample sparkline history per Metric Kind.
public actor TelemetryEngine {
    public let provider: any TelemetryProvider
    public private(set) var latestSample: TelemetrySample?
    public private(set) var history: TelemetryHistory

    public init(
        provider: any TelemetryProvider = LiveTelemetryProvider(),
        historyCapacity: Int = 60
    ) {
        self.provider = provider
        self.history = TelemetryHistory(capacity: historyCapacity)
    }

    /// Collects one Telemetry Sample from the provider and records it into the rolling history.
    @discardableResult
    public func pollOnce() -> TelemetrySample {
        let sample = provider.sample()
        latestSample = sample
        history.record(sample)
        return sample
    }

    /// Returns the chronological normalized sparkline history for the requested Metric Kind.
    public func values(for metric: MetricKind) -> [Double] {
        history.values(for: metric)
    }

    /// Returns a snapshot containing the latest sample and history after polling once.
    public func snapshotOnce() -> TelemetrySnapshot {
        let sample = pollOnce()
        return TelemetrySnapshot(sample: sample, history: history)
    }

    /// Streams periodic `TelemetrySnapshot` updates until the consumer terminates or cancels.
    public func stream(interval: Duration = .seconds(1)) -> AsyncStream<TelemetrySnapshot> {
        AsyncStream { continuation in
            let task = Task { [weak self] in
                while !Task.isCancelled {
                    guard let self else { break }
                    let snapshot = await self.snapshotOnce()
                    continuation.yield(snapshot)
                    do {
                        try await Task.sleep(for: interval)
                    } catch {
                        break
                    }
                }
                continuation.finish()
            }

            continuation.onTermination = { _ in
                task.cancel()
            }
        }
    }
}
