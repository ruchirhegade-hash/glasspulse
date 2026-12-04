import Foundation
import os
import Testing
@testable import GlassPulseCore

private final class SequenceTelemetryProvider: TelemetryProvider, Sendable {
    private let state: OSAllocatedUnfairLock<(samples: [TelemetrySample], index: Int)>

    init(samples: [TelemetrySample]) {
        self.state = OSAllocatedUnfairLock(initialState: (samples: samples, index: 0))
    }

    func sample() -> TelemetrySample {
        state.withLock { box in
            let current = box.samples[min(box.index, box.samples.count - 1)]
            box.index += 1
            return current
        }
    }
}

@Suite("TelemetryEngine")
struct TelemetryEngineTests {
    private static func makeSample(cpu: Double, mem: Double, gpu: Double, watts: Double) -> TelemetrySample {
        TelemetrySample(
            timestamp: Date(),
            cpu: CPUMetrics(
                totalUtilization: cpu,
                userUtilization: cpu * 0.7,
                systemUtilization: cpu * 0.3,
                idleUtilization: max(0, 1 - cpu),
                coreCount: 8
            ),
            memory: MemoryMetrics(
                totalBytes: 16_000_000_000,
                usedBytes: UInt64(16_000_000_000.0 * mem),
                freeBytes: UInt64(16_000_000_000.0 * (1 - mem)),
                activeBytes: 4_000_000_000,
                wiredBytes: 2_000_000_000,
                compressedBytes: 2_000_000_000,
                utilization: mem,
                pressure: mem >= 0.85 ? .critical : (mem >= 0.70 ? .warning : .nominal)
            ),
            gpu: GPUMetrics(isAvailable: true, deviceUtilization: gpu),
            power: PowerThermalMetrics(
                batteryPercent: 90,
                isCharging: false,
                isExternalPowerConnected: true,
                temperatureCelsius: 32.0,
                systemPowerWatts: watts,
                adapterWatts: 45,
                thermalLevel: .nominal
            )
        )
    }

    @Test("Polls injected provider, updates latestSample, and appends to rolling history")
    func pollsProviderAndBuildsHistory() async {
        let s1 = Self.makeSample(cpu: 0.20, mem: 0.40, gpu: 0.10, watts: 6.0)
        let s2 = Self.makeSample(cpu: 0.50, mem: 0.45, gpu: 0.30, watts: 12.0)
        let provider = SequenceTelemetryProvider(samples: [s1, s2])
        let engine = TelemetryEngine(provider: provider)

        let first = await engine.pollOnce()
        let second = await engine.pollOnce()

        #expect(first == s1)
        #expect(second == s2)
        #expect(await engine.latestSample == s2)
        #expect(await engine.values(for: .cpu) == [0.20, 0.50])
        #expect(await engine.values(for: .memory) == [0.40, 0.45])
        #expect(await engine.values(for: .gpu) == [0.10, 0.30])
        #expect(await engine.values(for: .power) == [0.10, 0.20])
    }

    @Test("Async stream emits snapshots on interval and terminates cleanly on cancellation")
    func streamsSnapshots() async {
        let s1 = Self.makeSample(cpu: 0.15, mem: 0.50, gpu: 0.05, watts: 6.0)
        let s2 = Self.makeSample(cpu: 0.35, mem: 0.55, gpu: 0.15, watts: 18.0)
        let engine = TelemetryEngine(provider: SequenceTelemetryProvider(samples: [s1, s2]))

        var received: [TelemetrySnapshot] = []
        for await snapshot in await engine.stream(interval: .milliseconds(10)) {
            received.append(snapshot)
            if received.count == 2 {
                break
            }
        }

        #expect(received.count == 2)
        #expect(received[0].sample == s1)
        #expect(received[1].sample == s2)
        #expect(received[1].history.values(for: .cpu) == [0.15, 0.35])
    }

    @Test("Live hardware probe collects valid telemetry on Apple Silicon without sudo")
    func liveHardwareSmokeTest() async throws {
        let provider = LiveTelemetryProvider()

        try await Task.sleep(for: .milliseconds(100))
        let first = provider.sample()

        #expect(first.cpu.coreCount > 0)
        #expect((0.0...1.0).contains(first.cpu.totalUtilization))
        #expect((0.0...1.0).contains(first.cpu.userUtilization))
        #expect((0.0...1.0).contains(first.cpu.systemUtilization))
        #expect(first.cpu.totalUtilization + first.cpu.idleUtilization > 0.5)

        try await Task.sleep(for: .milliseconds(50))
        let second = provider.sample()

        #expect(second.cpu.coreCount == first.cpu.coreCount)
        #expect((0.0...1.0).contains(second.cpu.totalUtilization))
        #expect((0.0...1.0).contains(second.cpu.userUtilization))
        #expect((0.0...1.0).contains(second.cpu.systemUtilization))

        #expect(second.memory.totalBytes > 0)
        #expect(second.memory.usedBytes > 0)
        #expect(second.memory.usedBytes <= second.memory.totalBytes)
        #expect((0.0...1.0).contains(second.memory.utilization))

        #expect((0.0...1.0).contains(second.gpu.deviceUtilization))
        if second.gpu.isAvailable {
            if let renderer = second.gpu.rendererUtilization {
                #expect((0.0...1.0).contains(renderer))
            }
            if let tiler = second.gpu.tilerUtilization {
                #expect((0.0...1.0).contains(tiler))
            }
        }

        if let battery = second.power.batteryPercent {
            #expect((0.0...100.0).contains(battery))
        }
        if let temp = second.power.temperatureCelsius {
            #expect((0.0...120.0).contains(temp))
        }
        if let watts = second.power.systemPowerWatts {
            #expect(watts >= 0.0 && watts < 500.0)
        }
    }
}
