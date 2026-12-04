import Darwin
import Foundation
import IOKit
import os

/// Zero-`sudo` native macOS telemetry provider backed by Mach (`host_processor_info`,
/// `host_statistics64`) and IOKit (`IOAccelerator`, `AppleSmartBattery`, `ProcessInfo.thermalState`).
public final class LiveTelemetryProvider: TelemetryProvider, Sendable {
    private let cpuCalculator: OSAllocatedUnfairLock<CPUUsageCalculator>

    public init() {
        let initialTicks = Self.readCPUTicks()?.ticks
        self.cpuCalculator = OSAllocatedUnfairLock(
            initialState: CPUUsageCalculator(previousTicks: initialTicks)
        )
    }

    public func sample() -> TelemetrySample {
        TelemetrySample(
            timestamp: Date(),
            cpu: sampleCPU(),
            memory: sampleMemory(),
            gpu: sampleGPU(),
            power: samplePowerAndThermals()
        )
    }

    private func sampleCPU() -> CPUMetrics {
        guard let reading = Self.readCPUTicks() else {
            return CPUMetrics.zero(coreCount: ProcessInfo.processInfo.processorCount)
        }
        return cpuCalculator.withLock { calculator in
            calculator.update(with: reading.ticks, coreCount: reading.coreCount)
        }
    }

    private static func readCPUTicks() -> (ticks: CPUTicks, coreCount: Int)? {
        var cpuCount: natural_t = 0
        var cpuInfo: processor_info_array_t?
        var cpuInfoCount: mach_msg_type_number_t = 0

        let result = host_processor_info(
            mach_host_self(),
            PROCESSOR_CPU_LOAD_INFO,
            &cpuCount,
            &cpuInfo,
            &cpuInfoCount
        )

        guard result == KERN_SUCCESS, let info = cpuInfo else {
            return nil
        }

        defer {
            let byteCount = vm_size_t(Int(cpuInfoCount) * MemoryLayout<integer_t>.stride)
            vm_deallocate(mach_task_self_, vm_address_t(bitPattern: info), byteCount)
        }

        let coreCount = Int(cpuCount)
        let stride = Int(CPU_STATE_MAX)
        var user: UInt64 = 0
        var system: UInt64 = 0
        var idle: UInt64 = 0
        var nice: UInt64 = 0

        for core in 0..<coreCount {
            let base = core * stride
            user &+= UInt64(UInt32(bitPattern: info[base + Int(CPU_STATE_USER)]))
            system &+= UInt64(UInt32(bitPattern: info[base + Int(CPU_STATE_SYSTEM)]))
            idle &+= UInt64(UInt32(bitPattern: info[base + Int(CPU_STATE_IDLE)]))
            nice &+= UInt64(UInt32(bitPattern: info[base + Int(CPU_STATE_NICE)]))
        }

        return (
            ticks: CPUTicks(user: user, system: system, idle: idle, nice: nice),
            coreCount: coreCount
        )
    }

    private func sampleMemory() -> MemoryMetrics {
        var pageSize: vm_size_t = 0
        guard host_page_size(mach_host_self(), &pageSize) == KERN_SUCCESS else {
            return .zero
        }

        var vmStats = vm_statistics64()
        var count = mach_msg_type_number_t(
            MemoryLayout<vm_statistics64_data_t>.stride / MemoryLayout<integer_t>.stride
        )

        let result = withUnsafeMutablePointer(to: &vmStats) { pointer in
            pointer.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { rebound in
                host_statistics64(mach_host_self(), HOST_VM_INFO64, rebound, &count)
            }
        }

        guard result == KERN_SUCCESS else {
            return .zero
        }

        let counters = RawMemoryCounters(
            pageSize: UInt64(pageSize),
            totalBytes: ProcessInfo.processInfo.physicalMemory,
            activePages: UInt64(vmStats.active_count),
            wiredPages: UInt64(vmStats.wire_count),
            compressedPages: UInt64(vmStats.compressor_page_count)
        )
        return MemorySnapshotParser.parse(counters)
    }

    private func sampleGPU() -> GPUMetrics {
        for dictionary in Self.readIORegistryProperties(serviceName: "IOAccelerator") {
            let parsed = IOAcceleratorParser.parse(acceleratorProperties: dictionary)
            if parsed.isAvailable {
                return parsed
            }
        }
        return .unavailable
    }

    private func samplePowerAndThermals() -> PowerThermalMetrics {
        let thermalState = ProcessInfo.processInfo.thermalState
        let properties = Self.readIORegistryProperties(serviceName: "AppleSmartBattery").first
        return SmartBatteryParser.parse(properties: properties, thermalState: thermalState)
    }

    private static func readIORegistryProperties(serviceName: String) -> [[String: Any]] {
        var iterator: io_iterator_t = 0
        let matchResult = IOServiceGetMatchingServices(
            kIOMainPortDefault,
            IOServiceMatching(serviceName),
            &iterator
        )
        guard matchResult == KERN_SUCCESS else {
            return []
        }
        defer { IOObjectRelease(iterator) }

        var results: [[String: Any]] = []
        while true {
            let service = IOIteratorNext(iterator)
            guard service != 0 else { break }
            defer { IOObjectRelease(service) }

            var propertiesRef: Unmanaged<CFMutableDictionary>?
            let propResult = IORegistryEntryCreateCFProperties(
                service,
                &propertiesRef,
                kCFAllocatorDefault,
                0
            )
            guard propResult == KERN_SUCCESS,
                  let dictionary = propertiesRef?.takeRetainedValue() as? [String: Any]
            else {
                continue
            }

            results.append(dictionary)
        }
        return results
    }
}
