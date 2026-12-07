import Darwin
import Foundation

/// macOS 1-, 5-, and 15-minute system load averages sourced from `getloadavg(3)`.
public struct LoadAverage: Codable, Equatable, Hashable, Sendable {
    public let oneMinute: Double
    public let fiveMinutes: Double
    public let fifteenMinutes: Double

    private static let posixLocale = Locale(identifier: "en_US_POSIX")

    public init(oneMinute: Double, fiveMinutes: Double, fifteenMinutes: Double) {
        self.oneMinute = oneMinute
        self.fiveMinutes = fiveMinutes
        self.fifteenMinutes = fifteenMinutes
    }

    public static let zero = LoadAverage(oneMinute: 0, fiveMinutes: 0, fifteenMinutes: 0)

    /// Formatted 1 / 5 / 15-minute load averages (e.g., `"2.41  2.32  2.09"`).
    public var formatted: String {
        String(
            format: "%.2f  %.2f  %.2f",
            locale: Self.posixLocale,
            oneMinute,
            fiveMinutes,
            fifteenMinutes
        )
    }

    /// Reads the host's current load averages without elevated privileges.
    public static func readCurrent() -> LoadAverage {
        var averages = [Double](repeating: 0, count: 3)
        let count = getloadavg(&averages, 3)
        guard count == 3 else {
            return .zero
        }
        return LoadAverage(
            oneMinute: averages[0],
            fiveMinutes: averages[1],
            fifteenMinutes: averages[2]
        )
    }
}

/// Abstraction over live process enumeration to allow deterministic testing.
public protocol ProcessListProvider: Sendable {
    func sampleProcesses(sortBy: ProcessSortKey, filter: String, limit: Int) async -> [ProcessSummary]
}

/// Zero-`sudo` live process provider backed by `/bin/ps -Aceo pid=,pcpu=,rss=,comm=`.
public final class LiveProcessProvider: ProcessListProvider, @unchecked Sendable {
    public static let psExecutablePath = "/bin/ps"
    public static let psArguments = ["-Aceo", "pid=,pcpu=,rss=,comm="]

    private let executablePath: String
    private let arguments: [String]

    public init(
        executablePath: String = LiveProcessProvider.psExecutablePath,
        arguments: [String] = LiveProcessProvider.psArguments
    ) {
        self.executablePath = executablePath
        self.arguments = arguments
    }

    /// Captures the raw `/bin/ps` stdout string off the main actor, returning `""` safely on error.
    public func sampleRawOutput() async -> String {
        let executablePath = self.executablePath
        let arguments = self.arguments
        return await withCheckedContinuation { continuation in
            DispatchQueue.global(qos: .utility).async {
                let output = Self.runPS(executablePath: executablePath, arguments: arguments)
                continuation.resume(returning: output)
            }
        }
    }

    /// Captures and aggregates all currently running processes without filtering or truncation
    /// so callers can re-sort or filter cached snapshots instantaneously between polls.
    public func sampleAllAggregated() async -> [ProcessSummary] {
        let output = await sampleRawOutput()
        return ProcessListParser.parse(
            psOutput: output,
            sortBy: .cpu,
            filter: "",
            limit: .max
        )
    }

    /// Captures, aggregates, filters, sorts, and limits currently running processes off the main actor.
    public func sampleProcesses(
        sortBy: ProcessSortKey = .cpu,
        filter: String = "",
        limit: Int = 30
    ) async -> [ProcessSummary] {
        let output = await sampleRawOutput()
        return ProcessListParser.parse(
            psOutput: output,
            sortBy: sortBy,
            filter: filter,
            limit: limit
        )
    }

    private static func runPS(executablePath: String, arguments: [String]) -> String {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: executablePath)
        process.arguments = arguments

        let stdoutPipe = Pipe()
        process.standardOutput = stdoutPipe
        process.standardError = FileHandle.nullDevice

        do {
            try process.run()
        } catch {
            return ""
        }

        // Drain stdout completely before waiting for exit so large process tables never deadlock the pipe.
        let data = (try? stdoutPipe.fileHandleForReading.readToEnd()) ?? Data()
        try? stdoutPipe.fileHandleForReading.close()
        process.waitUntilExit()

        guard process.terminationStatus == 0 else {
            return ""
        }

        return String(decoding: data, as: UTF8.self)
    }
}
