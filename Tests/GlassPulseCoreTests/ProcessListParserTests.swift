import Foundation
import Testing
@testable import GlassPulseCore

@Suite("ProcessListParser")
struct ProcessListParserTests {
    @Test("Parses macOS ps lines including command names with spaces, path basenames, and comma decimals")
    func parsesStandardLinesSpacesPathsAndDecimals() {
        let psOutput = """
          101  12.5  262144 WindowServer
          202   8,6  398416 T3 Code (Beta) Helper (Renderer)
          303   4.2  102400 /Applications/Google Chrome.app/Contents/MacOS/Google Chrome Helper
          404   0.5    8192 /usr/sbin/syslogd
          505   1.0    4096 /bin/zsh/
        """

        let summaries = ProcessListParser.parse(psOutput: psOutput, sortBy: .cpu, limit: 10)

        #expect(summaries.count == 5)
        #expect(summaries[0].name == "WindowServer")
        #expect(summaries[0].id == "WindowServer")
        #expect(abs(summaries[0].cpuPercent - 12.5) < 1e-9)
        #expect(summaries[0].memoryBytes == 262_144 * 1_024)
        #expect(summaries[0].instanceCount == 1)

        #expect(summaries[1].name == "T3 Code (Beta) Helper (Renderer)")
        #expect(abs(summaries[1].cpuPercent - 8.6) < 1e-9)
        #expect(summaries[1].memoryBytes == 398_416 * 1_024)

        #expect(summaries[2].name == "Google Chrome Helper")
        #expect(abs(summaries[2].cpuPercent - 4.2) < 1e-9)
        #expect(summaries[2].memoryBytes == 102_400 * 1_024)

        #expect(summaries[3].name == "zsh")
        #expect(summaries[4].name == "syslogd")
    }

    @Test("Aggregates duplicate command names by summing CPU, summing RSS bytes, and counting instances")
    func aggregatesDuplicateCommandNames() {
        let psOutput = """
        33605   6.5   95824 T3 Code (Beta) Helper
        33606   1.5   31408 T3 Code (Beta) Helper
        33607   2.0   10000 /Applications/T3 Code (Beta).app/Contents/MacOS/T3 Code (Beta) Helper
          120   5.0   50000 WindowServer
        """

        let summaries = ProcessListParser.parse(psOutput: psOutput, sortBy: .cpu, limit: 10)

        #expect(summaries.count == 2)
        #expect(summaries[0].name == "T3 Code (Beta) Helper")
        #expect(abs(summaries[0].cpuPercent - 10.0) < 1e-9)
        #expect(summaries[0].memoryBytes == (95_824 + 31_408 + 10_000) * 1_024)
        #expect(summaries[0].instanceCount == 3)

        #expect(summaries[1].name == "WindowServer")
        #expect(summaries[1].instanceCount == 1)
    }

    @Test("Sorts deterministically by CPU and Memory with full tie-breaking")
    func sortsDeterministicallyWithTieBreaking() {
        let psOutput = """
          1  10.0  2048 beta
          2  10.0  2048 Alpha
          3  10.0  4096 Gamma
          4   5.0  8192 Delta
          5   5.0  8192 alpha-mem
        """

        let byCPU = ProcessListParser.parse(psOutput: psOutput, sortBy: .cpu, limit: 10)
        #expect(byCPU.map(\.name) == ["Gamma", "Alpha", "beta", "alpha-mem", "Delta"])

        let byMemory = ProcessListParser.parse(psOutput: psOutput, sortBy: .memory, limit: 10)
        #expect(byMemory.map(\.name) == ["alpha-mem", "Delta", "Gamma", "Alpha", "beta"])

        // Re-sorting cached summaries without reparsing produces identical results
        let resorted = ProcessListParser.filterAndSort(byCPU, sortBy: .memory, filter: "", limit: 10)
        #expect(resorted == byMemory)
    }

    @Test("Applies case-insensitive substring filtering and respects limit truncation")
    func filtersCaseInsensitivelyAndTruncatesToLimit() {
        let psOutput = """
          1  30.0  10000 T3 Code (Beta) Helper
          2  20.0  20000 Google Chrome Helper
          3  10.0  30000 WindowServer
          4   5.0  40000 DockHelper
        """

        let helpers = ProcessListParser.parse(psOutput: psOutput, sortBy: .cpu, filter: "  helper ", limit: 10)
        #expect(helpers.map(\.name) == ["T3 Code (Beta) Helper", "Google Chrome Helper", "DockHelper"])

        let topTwoHelpers = ProcessListParser.parse(psOutput: psOutput, sortBy: .memory, filter: "HELPER", limit: 2)
        #expect(topTwoHelpers.map(\.name) == ["DockHelper", "Google Chrome Helper"])

        let emptyLimit = ProcessListParser.parse(psOutput: psOutput, sortBy: .cpu, filter: "", limit: 0)
        #expect(emptyLimit.isEmpty)

        let negativeLimit = ProcessListParser.parse(psOutput: psOutput, sortBy: .cpu, filter: "", limit: -5)
        #expect(negativeLimit.isEmpty)

        let whitespaceFilter = ProcessListParser.parse(psOutput: psOutput, sortBy: .cpu, filter: "   ", limit: 2)
        #expect(whitespaceFilter.map(\.name) == ["T3 Code (Beta) Helper", "Google Chrome Helper"])
    }

    @Test("Skips malformed, empty, header, and non-finite lines cleanly")
    func toleratesMalformedLines() {
        let psOutput = """
          PID  %CPU    RSS COMM

          bad   1.0   1024 NotAPid
          100   NaN   1024 NaNCpu
          101   inf   1024 InfCpu
          102  -2.0   1024 NegativeCpu
          103   1.0   -500 NegativeRss
          104   1.0   1024
          105   1.0   1024 ///
          106   1.0
          107   2.5   4096 Valid Process Name
        """

        let summaries = ProcessListParser.parse(psOutput: psOutput, sortBy: .cpu, limit: 10)
        #expect(summaries.count == 1)
        #expect(summaries[0].name == "Valid Process Name")
        #expect(abs(summaries[0].cpuPercent - 2.5) < 1e-9)
        #expect(summaries[0].memoryBytes == 4_096 * 1_024)
    }

    @Test("Formats ProcessSummary memory in KB, MB, and GB and round-trips Codable models")
    func formatsMemoryAndRoundTripsCodable() throws {
        let kbSummary = ProcessSummary(name: "tiny", cpuPercent: 0.1, memoryBytes: 512 * 1_024, instanceCount: 1)
        #expect(kbSummary.formattedMemory == "512 KB")

        let zeroSummary = ProcessSummary(name: "zero", cpuPercent: 0.0, memoryBytes: 0, instanceCount: 1)
        #expect(zeroSummary.formattedMemory == "0 KB")

        let oneMBSummary = ProcessSummary(name: "one", cpuPercent: 0.2, memoryBytes: 1_024 * 1_024, instanceCount: 1)
        #expect(abs(oneMBSummary.memoryMB - 1.0) < 1e-9)
        #expect(oneMBSummary.formattedMemory == "1 MB")

        let mbSummary = ProcessSummary(name: "medium", cpuPercent: 5.0, memoryBytes: 248 * 1_024 * 1_024, instanceCount: 2)
        #expect(abs(mbSummary.memoryMB - 248.0) < 1e-9)
        #expect(mbSummary.formattedMemory == "248 MB")

        let gbBytes = UInt64((1.2 * 1_024.0 * 1_024.0 * 1_024.0).rounded())
        let gbSummary = ProcessSummary(name: "large", cpuPercent: 45.0, memoryBytes: gbBytes, instanceCount: 4)
        #expect(gbSummary.formattedMemory == "1.2 GB")

        let encoded = try JSONEncoder().encode(gbSummary)
        let decoded = try JSONDecoder().decode(ProcessSummary.self, from: encoded)
        #expect(decoded == gbSummary)

        #expect(ProcessSortKey.allCases == [.cpu, .memory])
        #expect(ProcessSortKey.cpu.displayName == "CPU")
        #expect(ProcessSortKey.memory.displayName == "Memory")
        #expect(ProcessSortKey.cpu.id == "cpu")
        #expect(ProcessSortKey.memory.id == "memory")
    }

    @Test("LoadAverage formats cleanly and reads current macOS load averages")
    func loadAverageFormatsAndReadsCurrent() {
        #expect(LoadAverage.zero == LoadAverage(oneMinute: 0, fiveMinutes: 0, fifteenMinutes: 0))
        #expect(LoadAverage.zero.formatted == "0.00  0.00  0.00")

        let sample = LoadAverage(oneMinute: 2.41, fiveMinutes: 2.32, fifteenMinutes: 2.09)
        #expect(sample.formatted == "2.41  2.32  2.09")

        let current = LoadAverage.readCurrent()
        #expect(current.oneMinute.isFinite && current.oneMinute >= 0)
        #expect(current.fiveMinutes.isFinite && current.fiveMinutes >= 0)
        #expect(current.fifteenMinutes.isFinite && current.fifteenMinutes >= 0)
        #expect(current.oneMinute > 0 || current.fiveMinutes > 0 || current.fifteenMinutes > 0)
    }

    @Test("LiveProcessProvider samples real macOS processes without sudo and handles command errors safely")
    func liveProcessProviderSmokeAndErrorHandling() async {
        let provider = LiveProcessProvider()

        let rawOutput = await provider.sampleRawOutput()
        #expect(!rawOutput.isEmpty)

        let all = await provider.sampleAllAggregated()
        #expect(!all.isEmpty)
        #expect(all.allSatisfy { !$0.name.isEmpty && $0.instanceCount >= 1 && $0.cpuPercent >= 0 })

        let topByMemory = await provider.sampleProcesses(sortBy: .memory, filter: "", limit: 10)
        #expect(!topByMemory.isEmpty)
        #expect(topByMemory.count <= 10)
        if let first = topByMemory.first {
            #expect(first.memoryBytes > 0)
        }
        // Verify sorted descending by memoryBytes
        for pair in zip(topByMemory, topByMemory.dropFirst()) {
            #expect(pair.0.memoryBytes >= pair.1.memoryBytes)
        }

        // Invalid executable returns empty safely without throwing or hanging
        let brokenProvider = LiveProcessProvider(executablePath: "/nonexistent/glasspulse-missing-ps")
        let empty = await brokenProvider.sampleProcesses(sortBy: .cpu, filter: "", limit: 10)
        #expect(empty.isEmpty)
    }
}
