import Testing
@testable import GlassPulseCore

@Suite("CPUUsageCalculator")
struct CPUUsageCalculatorTests {
    @Test("First sample without prior ticks reports zero utilization and preserves core count")
    func firstSampleReturnsZero() {
        var calculator = CPUUsageCalculator()
        let first = CPUTicks(user: 1000, system: 500, idle: 8500, nice: 0)

        let metrics = calculator.update(with: first, coreCount: 8)

        #expect(metrics.totalUtilization == 0)
        #expect(metrics.userUtilization == 0)
        #expect(metrics.systemUtilization == 0)
        #expect(metrics.idleUtilization == 0)
        #expect(metrics.coreCount == 8)
    }

    @Test("Delta across two samples computes total, user+nice, system, and idle utilization")
    func normalDeltaComputesExpectedBreakdown() {
        var calculator = CPUUsageCalculator()
        _ = calculator.update(
            with: CPUTicks(user: 100, system: 50, idle: 850, nice: 0),
            coreCount: 8
        )

        // Deltas: user +200, nice +50 => user-space 250; system +150; idle +600 => total 1000
        let metrics = calculator.update(
            with: CPUTicks(user: 300, system: 200, idle: 1450, nice: 50),
            coreCount: 8
        )

        #expect(abs(metrics.userUtilization - 0.25) < 1e-9)
        #expect(abs(metrics.systemUtilization - 0.15) < 1e-9)
        #expect(abs(metrics.totalUtilization - 0.40) < 1e-9)
        #expect(abs(metrics.idleUtilization - 0.60) < 1e-9)
        #expect(metrics.coreCount == 8)
    }

    @Test("Identical consecutive ticks return zero without NaN")
    func zeroDeltaReturnsZero() {
        var calculator = CPUUsageCalculator()
        let ticks = CPUTicks(user: 500, system: 250, idle: 1000, nice: 10)
        _ = calculator.update(with: ticks, coreCount: 10)

        let metrics = calculator.update(with: ticks, coreCount: 10)

        #expect(metrics.totalUtilization == 0)
        #expect(!metrics.totalUtilization.isNaN)
        #expect(metrics.coreCount == 10)
    }

    @Test("Decreasing counters saturate to zero safely without overflow")
    func counterWrapOrResetHandledSafely() {
        var calculator = CPUUsageCalculator()
        _ = calculator.update(
            with: CPUTicks(user: 1000, system: 500, idle: 5000, nice: 100),
            coreCount: 8
        )

        // All counters dropped except system (+100) and idle (+300)
        let metrics = calculator.update(
            with: CPUTicks(user: 20, system: 600, idle: 5300, nice: 0),
            coreCount: 8
        )

        #expect(abs(metrics.userUtilization - 0.0) < 1e-9)
        #expect(abs(metrics.systemUtilization - 0.25) < 1e-9)
        #expect(abs(metrics.totalUtilization - 0.25) < 1e-9)
        #expect(abs(metrics.idleUtilization - 0.75) < 1e-9)
    }
}
