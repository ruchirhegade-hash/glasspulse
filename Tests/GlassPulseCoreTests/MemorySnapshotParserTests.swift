import Testing
@testable import GlassPulseCore

@Suite("MemorySnapshotParser")
struct MemorySnapshotParserTests {
    private let pageSize: UInt64 = 16_384 // 16 KiB Apple Silicon page
    private let sixteenGiB: UInt64 = 16 * 1_073_741_824

    @Test("Parses active, wired, compressed, used, free bytes and nominal pressure")
    func parsesNominalMemoryBreakdown() {
        // 16 GiB = 1_048_576 pages of 16 KiB
        // Active: 4 GiB (262_144 pages), Wired: 2 GiB (131_072 pages), Compressed: 2 GiB (131_072 pages) => 8 GiB used (50%)
        let counters = RawMemoryCounters(
            pageSize: pageSize,
            totalBytes: sixteenGiB,
            activePages: 262_144,
            wiredPages: 131_072,
            compressedPages: 131_072
        )

        let metrics = MemorySnapshotParser.parse(counters)

        #expect(metrics.totalBytes == sixteenGiB)
        #expect(metrics.activeBytes == 4 * 1_073_741_824)
        #expect(metrics.wiredBytes == 2 * 1_073_741_824)
        #expect(metrics.compressedBytes == 2 * 1_073_741_824)
        #expect(metrics.usedBytes == 8 * 1_073_741_824)
        #expect(metrics.freeBytes == 8 * 1_073_741_824)
        #expect(abs(metrics.utilization - 0.50) < 1e-9)
        #expect(metrics.pressure == .nominal)
    }

    @Test("Classifies warning and critical memory pressure bands")
    func classifiesPressureThresholds() {
        // 75% used -> warning (12 GiB of 16 GiB)
        let warningCounters = RawMemoryCounters(
            pageSize: pageSize,
            totalBytes: sixteenGiB,
            activePages: 524_288,      // 8 GiB
            wiredPages: 131_072,       // 2 GiB
            compressedPages: 131_072   // 2 GiB
        )
        #expect(MemorySnapshotParser.parse(warningCounters).pressure == .warning)

        // 87.5% used -> critical (14 GiB of 16 GiB)
        let criticalCounters = RawMemoryCounters(
            pageSize: pageSize,
            totalBytes: sixteenGiB,
            activePages: 655_360,      // 10 GiB
            wiredPages: 131_072,       // 2 GiB
            compressedPages: 131_072   // 2 GiB
        )
        #expect(MemorySnapshotParser.parse(criticalCounters).pressure == .critical)
    }

    @Test("Clamps overflowed page sums and handles zero total memory safely")
    func clampsOverflowAndZeroTotal() {
        let overflowCounters = RawMemoryCounters(
            pageSize: pageSize,
            totalBytes: 1_000_000,
            activePages: 100,
            wiredPages: 100,
            compressedPages: 100
        )
        let overflow = MemorySnapshotParser.parse(overflowCounters)
        #expect(overflow.usedBytes == 1_000_000)
        #expect(overflow.freeBytes == 0)
        #expect(overflow.utilization == 1.0)
        #expect(overflow.pressure == .critical)

        let zeroCounters = RawMemoryCounters(
            pageSize: pageSize,
            totalBytes: 0,
            activePages: 10,
            wiredPages: 10,
            compressedPages: 10
        )
        let zero = MemorySnapshotParser.parse(zeroCounters)
        #expect(zero == .zero)
    }
}
