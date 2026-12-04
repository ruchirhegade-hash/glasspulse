import Foundation

/// Pure parser for IOKit `IOAccelerator` properties and `PerformanceStatistics` dictionaries.
public enum IOAcceleratorParser {
    public static func parse(acceleratorProperties: [String: Any]?) -> GPUMetrics {
        guard let properties = acceleratorProperties,
              let performanceStats = properties["PerformanceStatistics"] as? [String: Any]
        else {
            return .unavailable
        }
        return parse(performanceStatistics: performanceStats)
    }

    public static func parse(performanceStatistics: [String: Any]?) -> GPUMetrics {
        guard let stats = performanceStatistics, !stats.isEmpty else {
            return .unavailable
        }

        let devicePercent = doubleValue(stats["Device Utilization %"])
        let rendererPercent = doubleValue(stats["Renderer Utilization %"])
        let tilerPercent = doubleValue(stats["Tiler Utilization %"])

        guard let primaryPercent = devicePercent ?? rendererPercent else {
            return .unavailable
        }

        let inUseMemory = uint64Value(stats["In use system memory"])
        let allocatedMemory = uint64Value(stats["Alloc system memory"])

        return GPUMetrics(
            isAvailable: true,
            deviceUtilization: clampUnit(primaryPercent / 100.0),
            rendererUtilization: rendererPercent.map { clampUnit($0 / 100.0) },
            tilerUtilization: tilerPercent.map { clampUnit($0 / 100.0) },
            inUseMemoryBytes: inUseMemory,
            allocatedMemoryBytes: allocatedMemory
        )
    }

    private static func doubleValue(_ raw: Any?) -> Double? {
        guard let number = raw as? NSNumber else { return nil }
        let value = number.doubleValue
        return value.isFinite ? value : nil
    }

    private static func uint64Value(_ raw: Any?) -> UInt64? {
        guard let number = raw as? NSNumber else { return nil }
        let signed = number.int64Value
        guard signed >= 0 else { return nil }
        return number.uint64Value
    }

    private static func clampUnit(_ value: Double) -> Double {
        min(max(value, 0.0), 1.0)
    }
}
