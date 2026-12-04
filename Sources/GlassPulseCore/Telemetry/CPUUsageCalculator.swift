import Foundation

/// Cumulative CPU tick counters aggregated across all logical cores from Mach `PROCESSOR_CPU_LOAD_INFO`.
public struct CPUTicks: Equatable, Hashable, Sendable {
    public let user: UInt64
    public let system: UInt64
    public let idle: UInt64
    public let nice: UInt64

    public init(user: UInt64, system: UInt64, idle: UInt64, nice: UInt64) {
        self.user = user
        self.system = system
        self.idle = idle
        self.nice = nice
    }
}

/// Computes normalized CPU utilization deltas between successive `CPUTicks` snapshots.
public struct CPUUsageCalculator: Sendable {
    private var previousTicks: CPUTicks?

    public init(previousTicks: CPUTicks? = nil) {
        self.previousTicks = previousTicks
    }

    /// Updates the calculator with the latest cumulative ticks and returns the interval `CPUMetrics`.
    public mutating func update(with current: CPUTicks, coreCount: Int) -> CPUMetrics {
        defer { previousTicks = current }

        guard let previous = previousTicks else {
            return CPUMetrics.zero(coreCount: coreCount)
        }

        return Self.usage(previous: previous, current: current, coreCount: coreCount)
    }

    /// Pure delta calculation between two cumulative tick snapshots.
    public static func usage(previous: CPUTicks, current: CPUTicks, coreCount: Int) -> CPUMetrics {
        let userDelta = saturatingDelta(current: current.user, previous: previous.user)
        let niceDelta = saturatingDelta(current: current.nice, previous: previous.nice)
        let systemDelta = saturatingDelta(current: current.system, previous: previous.system)
        let idleDelta = saturatingDelta(current: current.idle, previous: previous.idle)

        let combinedUserDelta = userDelta + niceDelta
        let totalDelta = combinedUserDelta + systemDelta + idleDelta

        guard totalDelta > 0 else {
            return CPUMetrics.zero(coreCount: coreCount)
        }

        let totalDouble = Double(totalDelta)
        let userUtilization = clampUnit(Double(combinedUserDelta) / totalDouble)
        let systemUtilization = clampUnit(Double(systemDelta) / totalDouble)
        let idleUtilization = clampUnit(Double(idleDelta) / totalDouble)
        let totalUtilization = clampUnit(Double(combinedUserDelta + systemDelta) / totalDouble)

        return CPUMetrics(
            totalUtilization: totalUtilization,
            userUtilization: userUtilization,
            systemUtilization: systemUtilization,
            idleUtilization: idleUtilization,
            coreCount: coreCount
        )
    }

    private static func saturatingDelta(current: UInt64, previous: UInt64) -> UInt64 {
        current >= previous ? current - previous : 0
    }

    private static func clampUnit(_ value: Double) -> Double {
        min(max(value, 0.0), 1.0)
    }
}
