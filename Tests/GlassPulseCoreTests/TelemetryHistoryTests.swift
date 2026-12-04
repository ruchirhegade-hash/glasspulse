import Foundation
import Testing
@testable import GlassPulseCore

@Suite("TelemetryHistory")
struct TelemetryHistoryTests {
    @Test("Clamps recorded values to 0...1 and preserves chronological order")
    func clampsAndPreservesOrder() {
        var history = TelemetryHistory(capacity: 60)
        history.record(-0.25, for: .cpu)
        history.record(0.35, for: .cpu)
        history.record(1.40, for: .cpu)

        #expect(history.values(for: .cpu) == [0.0, 0.35, 1.0])
        #expect(history.values(for: .memory).isEmpty)
    }

    @Test("Enforces 60-sample rolling window by evicting oldest samples")
    func capsAtSixtySamplesChronologically() {
        var history = TelemetryHistory()

        for index in 0..<75 {
            let value = Double(index) / 100.0
            history.record(value, for: .gpu)
        }

        let values = history.values(for: .gpu)
        #expect(values.count == 60)
        #expect(abs(values.first! - 0.15) < 1e-9)
        #expect(abs(values.last! - 0.74) < 1e-9)
    }

    @Test("Recording a TelemetrySample updates all four MetricKinds independently")
    func recordsFullTelemetrySample() {
        var history = TelemetryHistory()
        let sample = TelemetrySample(
            timestamp: Date(timeIntervalSince1970: 1_700_000_000),
            cpu: CPUMetrics(
                totalUtilization: 0.42,
                userUtilization: 0.30,
                systemUtilization: 0.12,
                idleUtilization: 0.58,
                coreCount: 8
            ),
            memory: MemoryMetrics(
                totalBytes: 16_000_000_000,
                usedBytes: 8_000_000_000,
                freeBytes: 8_000_000_000,
                activeBytes: 4_000_000_000,
                wiredBytes: 2_000_000_000,
                compressedBytes: 2_000_000_000,
                utilization: 0.50,
                pressure: .nominal
            ),
            gpu: GPUMetrics(isAvailable: true, deviceUtilization: 0.25),
            power: PowerThermalMetrics(
                batteryPercent: 80,
                isCharging: false,
                isExternalPowerConnected: false,
                temperatureCelsius: 31.0,
                systemPowerWatts: 15.0, // 15 / 60 => 0.25
                adapterWatts: nil,
                thermalLevel: .nominal
            )
        )

        history.record(sample)

        #expect(history.values(for: .cpu) == [0.42])
        #expect(history.values(for: .memory) == [0.50])
        #expect(history.values(for: .gpu) == [0.25])
        #expect(history.values(for: .power) == [0.25])
    }
}
