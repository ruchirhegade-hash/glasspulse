import Foundation
import Testing
@testable import GlassPulseCore

@Suite("SmartBatteryParser")
struct SmartBatteryParserTests {
    @Test("Parses AppleSmartBattery properties including temperature, system load watts, and adapter rating")
    func parsesFullBatteryProperties() {
        let properties: [String: Any] = [
            "CurrentCapacity": 84,
            "MaxCapacity": 100,
            "IsCharging": true,
            "ExternalConnected": true,
            "Temperature": 3055, // centi-degrees C => 30.55 °C
            "PowerTelemetryData": [
                "SystemLoad": 10173, // mW => 10.173 W
            ],
            "AdapterDetails": [
                "Watts": 45,
            ],
        ]

        let metrics = SmartBatteryParser.parse(properties: properties, thermalState: .fair)

        #expect(abs((metrics.batteryPercent ?? -1) - 84.0) < 1e-9)
        #expect(metrics.isCharging == true)
        #expect(metrics.isExternalPowerConnected == true)
        #expect(abs((metrics.temperatureCelsius ?? -1) - 30.55) < 1e-9)
        #expect(abs((metrics.systemPowerWatts ?? -1) - 10.173) < 1e-9)
        #expect(abs((metrics.adapterWatts ?? -1) - 45.0) < 1e-9)
        #expect(metrics.thermalLevel == .fair)
    }

    @Test("Computes percentage when CurrentCapacity and MaxCapacity are raw mAh values")
    func parsesRawCapacityRatio() {
        let properties: [String: Any] = [
            "CurrentCapacity": 2500,
            "MaxCapacity": 5000,
            "IsCharging": false,
            "ExternalConnected": false,
        ]

        let metrics = SmartBatteryParser.parse(properties: properties, thermalState: .nominal)

        #expect(abs((metrics.batteryPercent ?? -1) - 50.0) < 1e-9)
        #expect(metrics.isCharging == false)
        #expect(metrics.isExternalPowerConnected == false)
        #expect(metrics.temperatureCelsius == nil)
        #expect(metrics.systemPowerWatts == nil)
        #expect(metrics.adapterWatts == nil)
        #expect(metrics.thermalLevel == .nominal)
    }

    @Test("Handles desktop Macs with no battery service while preserving thermal state")
    func handlesMissingBatteryService() {
        let metrics = SmartBatteryParser.parse(properties: nil, thermalState: .serious)

        #expect(metrics.batteryPercent == nil)
        #expect(metrics.isCharging == false)
        #expect(metrics.isExternalPowerConnected == false)
        #expect(metrics.temperatureCelsius == nil)
        #expect(metrics.systemPowerWatts == nil)
        #expect(metrics.adapterWatts == nil)
        #expect(metrics.thermalLevel == .serious)
    }
}
