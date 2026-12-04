import Foundation

/// Raw Mach virtual memory page counters captured from `host_statistics64` (`HOST_VM_INFO64`).
public struct RawMemoryCounters: Equatable, Hashable, Sendable {
    public let pageSize: UInt64
    public let totalBytes: UInt64
    public let activePages: UInt64
    public let wiredPages: UInt64
    public let compressedPages: UInt64

    public init(
        pageSize: UInt64,
        totalBytes: UInt64,
        activePages: UInt64,
        wiredPages: UInt64,
        compressedPages: UInt64
    ) {
        self.pageSize = pageSize
        self.totalBytes = totalBytes
        self.activePages = activePages
        self.wiredPages = wiredPages
        self.compressedPages = compressedPages
    }
}

/// Pure parser converting Mach VM page counters and physical RAM size into `MemoryMetrics`.
public enum MemorySnapshotParser {
    public static func parse(_ counters: RawMemoryCounters) -> MemoryMetrics {
        guard counters.totalBytes > 0 else {
            return .zero
        }

        let activeBytes = saturatingMultiply(counters.activePages, counters.pageSize)
        let wiredBytes = saturatingMultiply(counters.wiredPages, counters.pageSize)
        let compressedBytes = saturatingMultiply(counters.compressedPages, counters.pageSize)

        let rawUsed = saturatingAdd(saturatingAdd(activeBytes, wiredBytes), compressedBytes)

        let usedBytes = min(rawUsed, counters.totalBytes)
        let freeBytes = counters.totalBytes - usedBytes
        let utilization = min(max(Double(usedBytes) / Double(counters.totalBytes), 0.0), 1.0)

        let pressure: MemoryPressure
        if utilization >= 0.85 {
            pressure = .critical
        } else if utilization >= 0.70 {
            pressure = .warning
        } else {
            pressure = .nominal
        }

        return MemoryMetrics(
            totalBytes: counters.totalBytes,
            usedBytes: usedBytes,
            freeBytes: freeBytes,
            activeBytes: activeBytes,
            wiredBytes: wiredBytes,
            compressedBytes: compressedBytes,
            utilization: utilization,
            pressure: pressure
        )
    }

    private static func saturatingMultiply(_ lhs: UInt64, _ rhs: UInt64) -> UInt64 {
        let (value, overflow) = lhs.multipliedReportingOverflow(by: rhs)
        return overflow ? UInt64.max : value
    }

    private static func saturatingAdd(_ lhs: UInt64, _ rhs: UInt64) -> UInt64 {
        let (value, overflow) = lhs.addingReportingOverflow(rhs)
        return overflow ? UInt64.max : value
    }
}
