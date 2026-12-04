import Foundation
import GlassPulseCore

/// Shared compact telemetry readout formatting used by the Menu Bar popover and Settings Window.
enum MetricReadoutFormatter {
    static func compactReadout(
        for metric: MetricKind,
        in sample: TelemetrySample,
        hasReceivedLiveSample: Bool
    ) -> String {
        guard hasReceivedLiveSample else { return "--" }
        switch metric {
        case .cpu:
            return "\(Int(sample.cpu.totalPercent.rounded()))%"
        case .memory:
            return "\(Int(sample.memory.percent.rounded()))%"
        case .gpu:
            return sample.gpu.isAvailable ? "\(Int(sample.gpu.devicePercent.rounded()))%" : "N/A"
        case .power:
            if let watts = sample.power.systemPowerWatts {
                return String(format: "%.0fW", watts)
            }
            if let battery = sample.power.batteryPercent {
                return "\(Int(battery.rounded()))%"
            }
            if let temp = sample.power.temperatureCelsius {
                return String(format: "%.0f°C", temp)
            }
            return sample.power.thermalLevel.label
        }
    }
}
