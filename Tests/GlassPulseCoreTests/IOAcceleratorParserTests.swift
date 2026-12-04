import Testing
@testable import GlassPulseCore

@Suite("IOAcceleratorParser")
struct IOAcceleratorParserTests {
    @Test("Parses complete Apple Silicon PerformanceStatistics dictionary")
    func parsesCompletePerformanceStatistics() {
        let stats: [String: Any] = [
            "Device Utilization %": 42,
            "Renderer Utilization %": 38,
            "Tiler Utilization %": 19,
            "In use system memory": UInt64(303_579_136),
            "Alloc system memory": UInt64(1_632_403_456),
        ]

        let metrics = IOAcceleratorParser.parse(performanceStatistics: stats)

        #expect(metrics.isAvailable == true)
        #expect(abs(metrics.deviceUtilization - 0.42) < 1e-9)
        #expect(abs((metrics.rendererUtilization ?? -1) - 0.38) < 1e-9)
        #expect(abs((metrics.tilerUtilization ?? -1) - 0.19) < 1e-9)
        #expect(metrics.inUseMemoryBytes == 303_579_136)
        #expect(metrics.allocatedMemoryBytes == 1_632_403_456)
    }

    @Test("Extracts nested PerformanceStatistics from full IOAccelerator properties")
    func parsesNestedAcceleratorProperties() {
        let properties: [String: Any] = [
            "IOClass": "AGXAcceleratorG13G",
            "PerformanceStatistics": [
                "Device Utilization %": 125, // out-of-range should clamp to 1.0
                "In use system memory": 512_000_000,
            ],
        ]

        let metrics = IOAcceleratorParser.parse(acceleratorProperties: properties)

        #expect(metrics.isAvailable == true)
        #expect(metrics.deviceUtilization == 1.0)
        #expect(metrics.rendererUtilization == nil)
        #expect(metrics.tilerUtilization == nil)
        #expect(metrics.inUseMemoryBytes == 512_000_000)
        #expect(metrics.allocatedMemoryBytes == nil)
    }

    @Test("Returns unavailable when PerformanceStatistics is missing or lacks utilization keys")
    func handlesMissingKeysGracefully() {
        #expect(IOAcceleratorParser.parse(performanceStatistics: nil) == .unavailable)
        #expect(IOAcceleratorParser.parse(performanceStatistics: [:]) == .unavailable)
        #expect(IOAcceleratorParser.parse(acceleratorProperties: ["IOClass": "Unknown"]) == .unavailable)
    }
}
