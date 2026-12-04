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
            guard let current = IORegistryValue.doubleValue(properties["CurrentCapacity"]),
                  let maxCapacity = IORegistryValue.doubleValue(properties["MaxCapacity"]),
                  maxCapacity > 0
            else {
                return nil
            }
            return min(max((current / maxCapacity) * 100.0, 0.0), 100.0)
        }()

        let isCharging = IORegistryValue.boolValue(properties["IsCharging"]) ?? false
        let isExternalPowerConnected = IORegistryValue.boolValue(properties["ExternalConnected"]) ?? false

        // AppleSmartBattery reports Temperature in centi-degrees Celsius (e.g. 3055 => 30.55 °C).
        let temperatureCelsius: Double? = {
            guard let rawTemp = IORegistryValue.doubleValue(properties["Temperature"]),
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
                  let systemLoadMilliwatts = IORegistryValue.doubleValue(telemetry["SystemLoad"]),
                  systemLoadMilliwatts >= 0
            else {
                return nil
            }
            return systemLoadMilliwatts / 1000.0
        }()

        let adapterWatts: Double? = {
            guard let adapter = properties["AdapterDetails"] as? [String: Any],
                  let watts = IORegistryValue.doubleValue(adapter["Watts"]),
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
}
