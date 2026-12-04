import Foundation

/// Pure parser for IOKit `AppleSmartBattery` properties paired with `ProcessInfo.ThermalState`.
public enum SmartBatteryParser {
    public static func parse(
        properties: [String: Any]?,
        thermalState: ProcessInfo.ThermalState
    ) -> PowerThermalMetrics {
        let thermalLevel = ThermalLevel(processThermalState: thermalState)

        guard let properties else {
            return PowerThermalMetrics(
                batteryPercent: nil,
                isCharging: false,
                isExternalPowerConnected: false,
                temperatureCelsius: nil,
                systemPowerWatts: nil,
                adapterWatts: nil,
                thermalLevel: thermalLevel
            )
        }

        let batteryPercent: Double? = {
            guard let current = doubleValue(properties["CurrentCapacity"]),
                  let maxCapacity = doubleValue(properties["MaxCapacity"]),
                  maxCapacity > 0
            else {
                return nil
            }
            return min(max((current / maxCapacity) * 100.0, 0.0), 100.0)
        }()

        let isCharging = boolValue(properties["IsCharging"]) ?? false
        let isExternalPowerConnected = boolValue(properties["ExternalConnected"]) ?? false

        // AppleSmartBattery reports Temperature in centi-degrees Celsius (e.g. 3055 => 30.55 °C).
        let temperatureCelsius: Double? = {
            guard let rawTemp = doubleValue(properties["Temperature"]),
                  rawTemp > 0,
                  rawTemp < 15_000
            else {
                return nil
            }
            return rawTemp / 100.0
        }()

        // PowerTelemetryData.SystemLoad is reported in milliwatts (mW).
        let systemPowerWatts: Double? = {
            guard let telemetry = properties["PowerTelemetryData"] as? [String: Any],
                  let systemLoadMilliwatts = doubleValue(telemetry["SystemLoad"]),
                  systemLoadMilliwatts >= 0
            else {
                return nil
            }
            return systemLoadMilliwatts / 1000.0
        }()

        let adapterWatts: Double? = {
            guard let adapter = properties["AdapterDetails"] as? [String: Any],
                  let watts = doubleValue(adapter["Watts"]),
                  watts > 0
            else {
                return nil
            }
            return watts
        }()

        return PowerThermalMetrics(
            batteryPercent: batteryPercent,
            isCharging: isCharging,
            isExternalPowerConnected: isExternalPowerConnected,
            temperatureCelsius: temperatureCelsius,
            systemPowerWatts: systemPowerWatts,
            adapterWatts: adapterWatts,
            thermalLevel: thermalLevel
        )
    }

    private static func doubleValue(_ raw: Any?) -> Double? {
        guard let number = raw as? NSNumber else { return nil }
        let value = number.doubleValue
        return value.isFinite ? value : nil
    }

    private static func boolValue(_ raw: Any?) -> Bool? {
        if let bool = raw as? Bool {
            return bool
        }
        if let number = raw as? NSNumber {
            return number.boolValue
        }
        return nil
    }
}
