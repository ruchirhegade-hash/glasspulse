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

        let devicePercent = IORegistryValue.doubleValue(stats["Device Utilization %"])
        let rendererPercent = IORegistryValue.doubleValue(stats["Renderer Utilization %"])
        let tilerPercent = IORegistryValue.doubleValue(stats["Tiler Utilization %"])

        guard let primaryPercent = devicePercent ?? rendererPercent else {
            return .unavailable
        }

        let inUseMemory = IORegistryValue.uint64Value(stats["In use system memory"])
        let allocatedMemory = IORegistryValue.uint64Value(stats["Alloc system memory"])

        return GPUMetrics(
            isAvailable: true,
            deviceUtilization: clampUnit(primaryPercent / 100.0),
            rendererUtilization: rendererPercent.map { clampUnit($0 / 100.0) },
            tilerUtilization: tilerPercent.map { clampUnit($0 / 100.0) },
            inUseMemoryBytes: inUseMemory,
            allocatedMemoryBytes: allocatedMemory
        )
    }

    private static func clampUnit(_ value: Double) -> Double {
        min(max(value, 0.0), 1.0)
    }
}
