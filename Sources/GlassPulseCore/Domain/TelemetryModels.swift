import Foundation

/// CPU utilization breakdown and logical core count.
public struct CPUMetrics: Codable, Hashable, Sendable {
    /// Total active utilization in `0...1` (user + system).
    public let totalUtilization: Double
    /// User-space utilization (including nice) in `0...1`.
    public let userUtilization: Double
    /// Kernel/system utilization in `0...1`.
    public let systemUtilization: Double
    /// Idle fraction in `0...1`.
    public let idleUtilization: Double
    /// Number of logical CPU cores reported by the host.
    public let coreCount: Int

    public init(
        totalUtilization: Double,
        userUtilization: Double,
        systemUtilization: Double,
        idleUtilization: Double,
        coreCount: Int
    ) {
        self.totalUtilization = totalUtilization
        self.userUtilization = userUtilization
        self.systemUtilization = systemUtilization
        self.idleUtilization = idleUtilization
        self.coreCount = coreCount
    }

    public var totalPercent: Double { totalUtilization * 100.0 }
    public var userPercent: Double { userUtilization * 100.0 }
    public var systemPercent: Double { systemUtilization * 100.0 }

    public static func zero(coreCount: Int = 0) -> CPUMetrics {
        CPUMetrics(
            totalUtilization: 0,
            userUtilization: 0,
            systemUtilization: 0,
            idleUtilization: 0,
            coreCount: coreCount
        )
    }
}

/// Coarse memory pressure band derived from physical RAM utilization.
public enum MemoryPressure: String, Codable, Hashable, Sendable {
    case nominal
    case warning
    case critical

    public var label: String {
        switch self {
        case .nominal:
            "Nominal"
        case .warning:
            "Warning"
        case .critical:
            "Critical"
        }
    }
}

/// Physical memory usage, category breakdown, and pressure band.
public struct MemoryMetrics: Codable, Hashable, Sendable {
    public let totalBytes: UInt64
    public let usedBytes: UInt64
    public let freeBytes: UInt64
    public let activeBytes: UInt64
    public let wiredBytes: UInt64
    public let compressedBytes: UInt64
    /// Used fraction of total RAM in `0...1`.
    public let utilization: Double
    public let pressure: MemoryPressure

    public init(
        totalBytes: UInt64,
        usedBytes: UInt64,
        freeBytes: UInt64,
        activeBytes: UInt64,
        wiredBytes: UInt64,
        compressedBytes: UInt64,
        utilization: Double,
        pressure: MemoryPressure
    ) {
        self.totalBytes = totalBytes
        self.usedBytes = usedBytes
        self.freeBytes = freeBytes
        self.activeBytes = activeBytes
        self.wiredBytes = wiredBytes
        self.compressedBytes = compressedBytes
        self.utilization = utilization
        self.pressure = pressure
    }

    private static let bytesPerGiB: Double = 1_073_741_824.0

    public var totalGB: Double { Double(totalBytes) / Self.bytesPerGiB }
    public var usedGB: Double { Double(usedBytes) / Self.bytesPerGiB }
    public var freeGB: Double { Double(freeBytes) / Self.bytesPerGiB }
    public var activeGB: Double { Double(activeBytes) / Self.bytesPerGiB }
    public var wiredGB: Double { Double(wiredBytes) / Self.bytesPerGiB }
    public var compressedGB: Double { Double(compressedBytes) / Self.bytesPerGiB }
    public var percent: Double { utilization * 100.0 }

    public static let zero = MemoryMetrics(
        totalBytes: 0,
        usedBytes: 0,
        freeBytes: 0,
        activeBytes: 0,
        wiredBytes: 0,
        compressedBytes: 0,
        utilization: 0,
        pressure: .nominal
    )
}

/// GPU utilization and memory metrics sourced from IOKit `IOAccelerator`.
public struct GPUMetrics: Codable, Hashable, Sendable {
    public let isAvailable: Bool
    /// Overall GPU device utilization in `0...1`.
    public let deviceUtilization: Double
    /// Renderer utilization in `0...1` when exposed by the driver.
    public let rendererUtilization: Double?
    /// Tiler utilization in `0...1` when exposed by the driver.
    public let tilerUtilization: Double?
    /// Currently in-use GPU system memory in bytes, if reported.
    public let inUseMemoryBytes: UInt64?
    /// Allocated GPU system memory in bytes, if reported.
    public let allocatedMemoryBytes: UInt64?

    public init(
        isAvailable: Bool,
        deviceUtilization: Double,
        rendererUtilization: Double? = nil,
        tilerUtilization: Double? = nil,
        inUseMemoryBytes: UInt64? = nil,
        allocatedMemoryBytes: UInt64? = nil
    ) {
        self.isAvailable = isAvailable
        self.deviceUtilization = deviceUtilization
        self.rendererUtilization = rendererUtilization
        self.tilerUtilization = tilerUtilization
        self.inUseMemoryBytes = inUseMemoryBytes
        self.allocatedMemoryBytes = allocatedMemoryBytes
    }

    public var devicePercent: Double { deviceUtilization * 100.0 }

    public static let unavailable = GPUMetrics(
        isAvailable: false,
        deviceUtilization: 0,
        rendererUtilization: nil,
        tilerUtilization: nil,
        inUseMemoryBytes: nil,
        allocatedMemoryBytes: nil
    )
}

/// macOS thermal state mapped from `ProcessInfo.ThermalState`.
public enum ThermalLevel: String, Codable, Hashable, Sendable, Comparable {
    case nominal
    case fair
    case serious
    case critical

    public init(processThermalState: ProcessInfo.ThermalState) {
        switch processThermalState {
        case .nominal:
            self = .nominal
        case .fair:
            self = .fair
        case .serious:
            self = .serious
        case .critical:
            self = .critical
        @unknown default:
            self = .nominal
        }
    }

    public var label: String {
        switch self {
        case .nominal:
            "Nominal"
        case .fair:
            "Fair"
        case .serious:
            "Serious"
        case .critical:
            "Critical"
        }
    }

    public var normalizedLevel: Double {
        switch self {
        case .nominal:
            0.25
        case .fair:
            0.5
        case .serious:
            0.75
        case .critical:
            1.0
        }
    }

    private var sortOrder: Int {
        switch self {
        case .nominal: 0
        case .fair: 1
        case .serious: 2
        case .critical: 3
        }
    }

    public static func < (lhs: ThermalLevel, rhs: ThermalLevel) -> Bool {
        lhs.sortOrder < rhs.sortOrder
    }
}

/// Battery, system power draw, temperature sensor, and macOS thermal level readings.
public struct PowerThermalMetrics: Codable, Hashable, Sendable {
    /// Battery charge percentage in `0...100`, or `nil` on desktop Macs without a battery.
    public let batteryPercent: Double?
    public let isCharging: Bool
    public let isExternalPowerConnected: Bool
    /// Battery/chassis sensor temperature in degrees Celsius, when available.
    public let temperatureCelsius: Double?
    /// Instantaneous system power load in Watts, when available.
    public let systemPowerWatts: Double?
    /// Connected external power adapter rating in Watts, when available.
    public let adapterWatts: Double?
    public let thermalLevel: ThermalLevel

    public init(
        batteryPercent: Double?,
        isCharging: Bool,
        isExternalPowerConnected: Bool,
        temperatureCelsius: Double?,
        systemPowerWatts: Double?,
        adapterWatts: Double?,
        thermalLevel: ThermalLevel
    ) {
        self.batteryPercent = batteryPercent
        self.isCharging = isCharging
        self.isExternalPowerConnected = isExternalPowerConnected
        self.temperatureCelsius = temperatureCelsius
        self.systemPowerWatts = systemPowerWatts
        self.adapterWatts = adapterWatts
        self.thermalLevel = thermalLevel
    }

    /// Normalized `0...1` signal for sparkline history: prefers live system power draw
    /// scaled against a 60W reference envelope, falling back to battery percentage or thermal level.
    public var normalizedPowerSignal: Double {
        if let watts = systemPowerWatts {
            return min(max(watts / 60.0, 0.0), 1.0)
        }
        if let batteryPercent {
            return min(max(batteryPercent / 100.0, 0.0), 1.0)
        }
        return thermalLevel.normalizedLevel
    }
}

/// A single point-in-time snapshot of live readings across all four Metric Kinds.
public struct TelemetrySample: Codable, Hashable, Sendable {
    public let timestamp: Date
    public let cpu: CPUMetrics
    public let memory: MemoryMetrics
    public let gpu: GPUMetrics
    public let power: PowerThermalMetrics

    public init(
        timestamp: Date = Date(),
        cpu: CPUMetrics,
        memory: MemoryMetrics,
        gpu: GPUMetrics,
        power: PowerThermalMetrics
    ) {
        self.timestamp = timestamp
        self.cpu = cpu
        self.memory = memory
        self.gpu = gpu
        self.power = power
    }

    /// Returns a normalized `0...1` value suitable for sparklines and progress rings.
    public func normalizedValue(for metric: MetricKind) -> Double {
        let raw: Double = switch metric {
        case .cpu:
            cpu.totalUtilization
        case .memory:
            memory.utilization
        case .gpu:
            gpu.isAvailable ? gpu.deviceUtilization : 0.0
        case .power:
            power.normalizedPowerSignal
        }
        return min(max(raw, 0.0), 1.0)
    }
}
