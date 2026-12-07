import Foundation

/// Aggregated CPU and resident memory usage for all running processes sharing a command name.
public struct ProcessSummary: Identifiable, Codable, Hashable, Sendable {
    public var id: String { name }
    public let name: String
    public let cpuPercent: Double
    public let memoryBytes: UInt64
    public let instanceCount: Int

    private static let posixLocale = Locale(identifier: "en_US_POSIX")
    private static let bytesPerKiB: Double = 1_024.0
    private static let bytesPerMiB: Double = 1_048_576.0

    public init(
        name: String,
        cpuPercent: Double,
        memoryBytes: UInt64,
        instanceCount: Int = 1
    ) {
        self.name = name
        self.cpuPercent = cpuPercent
        self.memoryBytes = memoryBytes
        self.instanceCount = instanceCount
    }

    /// Resident memory usage in MiB.
    public var memoryMB: Double {
        Double(memoryBytes) / Self.bytesPerMiB
    }

    /// Compact human-readable resident memory readout (`"1.2 GB"`, `"248 MB"`, or `"512 KB"`).
    public var formattedMemory: String {
        let mb = memoryMB
        if mb >= 1_024.0 {
            let gb = mb / 1_024.0
            return String(format: "%.1f GB", locale: Self.posixLocale, gb)
        }
        if mb >= 1.0 {
            return "\(Int(mb.rounded())) MB"
        }
        let kb = Double(memoryBytes) / Self.bytesPerKiB
        return "\(Int(kb.rounded())) KB"
    }
}

/// Sort dimension for aggregated process summaries.
public enum ProcessSortKey: String, CaseIterable, Identifiable, Codable, Hashable, Sendable {
    case cpu
    case memory

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .cpu:
            "CPU"
        case .memory:
            "Memory"
        }
    }
}

/// Pure parser that converts `ps -Aceo pid=,pcpu=,rss=,comm=` output into aggregated `ProcessSummary` values.
public enum ProcessListParser {
    private struct Aggregate {
        var cpuPercent: Double
        var memoryBytes: UInt64
        var instanceCount: Int
    }

    /// Parses raw `ps -Aceo pid=,pcpu=,rss=,comm=` output, aggregates duplicate command names,
    /// filters by case-insensitive substring, sorts deterministically, and truncates to `limit`.
    public static func parse(
        psOutput: String,
        sortBy: ProcessSortKey = .cpu,
        filter: String = "",
        limit: Int = 30
    ) -> [ProcessSummary] {
        var aggregatedByName: [String: Aggregate] = [:]

        for line in psOutput.split(whereSeparator: \.isNewline) {
            guard let entry = parseLine(line) else {
                continue
            }
            if var existing = aggregatedByName[entry.name] {
                existing.cpuPercent += entry.cpuPercent
                let (sumBytes, overflow) = existing.memoryBytes.addingReportingOverflow(entry.memoryBytes)
                existing.memoryBytes = overflow ? UInt64.max : sumBytes
                existing.instanceCount += 1
                aggregatedByName[entry.name] = existing
            } else {
                aggregatedByName[entry.name] = Aggregate(
                    cpuPercent: entry.cpuPercent,
                    memoryBytes: entry.memoryBytes,
                    instanceCount: 1
                )
            }
        }

        let summaries = aggregatedByName.map { name, aggregate in
            ProcessSummary(
                name: name,
                cpuPercent: aggregate.cpuPercent,
                memoryBytes: aggregate.memoryBytes,
                instanceCount: aggregate.instanceCount
            )
        }

        return filterAndSort(summaries, sortBy: sortBy, filter: filter, limit: limit)
    }

    /// Filters, sorts deterministically, and truncates a previously aggregated list of `ProcessSummary` items.
    public static func filterAndSort(
        _ summaries: [ProcessSummary],
        sortBy: ProcessSortKey = .cpu,
        filter: String = "",
        limit: Int = 30
    ) -> [ProcessSummary] {
        let safeLimit = max(0, limit)
        guard safeLimit > 0 else {
            return []
        }

        let trimmedFilter = filter.trimmingCharacters(in: .whitespacesAndNewlines)
        let filtered: [ProcessSummary]
        if trimmedFilter.isEmpty {
            filtered = summaries
        } else {
            filtered = summaries.filter { $0.name.localizedCaseInsensitiveContains(trimmedFilter) }
        }

        let sorted = filtered.sorted { lhs, rhs in
            switch sortBy {
            case .cpu:
                if lhs.cpuPercent != rhs.cpuPercent {
                    return lhs.cpuPercent > rhs.cpuPercent
                }
                if lhs.memoryBytes != rhs.memoryBytes {
                    return lhs.memoryBytes > rhs.memoryBytes
                }
            case .memory:
                if lhs.memoryBytes != rhs.memoryBytes {
                    return lhs.memoryBytes > rhs.memoryBytes
                }
                if lhs.cpuPercent != rhs.cpuPercent {
                    return lhs.cpuPercent > rhs.cpuPercent
                }
            }
            let comparison = lhs.name.localizedCaseInsensitiveCompare(rhs.name)
            if comparison != .orderedSame {
                return comparison == .orderedAscending
            }
            return lhs.name < rhs.name
        }

        return Array(sorted.prefix(safeLimit))
    }

    private static func parseLine(_ line: Substring) -> (name: String, cpuPercent: Double, memoryBytes: UInt64)? {
        var cursor = line.startIndex
        let end = line.endIndex

        func skipWhitespace() {
            while cursor < end, line[cursor].isWhitespace {
                cursor = line.index(after: cursor)
            }
        }

        func readToken() -> Substring? {
            skipWhitespace()
            guard cursor < end else { return nil }
            let start = cursor
            while cursor < end, !line[cursor].isWhitespace {
                cursor = line.index(after: cursor)
            }
            return line[start..<cursor]
        }

        guard let pidToken = readToken(),
              Int(pidToken) != nil,
              let cpuToken = readToken(),
              let cpuPercent = parseDouble(cpuToken),
              cpuPercent.isFinite,
              cpuPercent >= 0,
              let rssToken = readToken(),
              let rssKiB = UInt64(rssToken)
        else {
            return nil
        }

        skipWhitespace()
        guard cursor < end else { return nil }

        let rawComm = line[cursor..<end].trimmingCharacters(in: .whitespacesAndNewlines)
        guard let name = normalizeCommandName(rawComm) else {
            return nil
        }

        let (bytes, overflow) = rssKiB.multipliedReportingOverflow(by: 1_024)
        let memoryBytes = overflow ? UInt64.max : bytes

        return (name: name, cpuPercent: cpuPercent, memoryBytes: memoryBytes)
    }

    private static func parseDouble(_ token: Substring) -> Double? {
        if let value = Double(token) {
            return value
        }
        if token.contains(",") {
            return Double(token.replacingOccurrences(of: ",", with: "."))
        }
        return nil
    }

    private static func normalizeCommandName(_ rawComm: String) -> String? {
        guard !rawComm.isEmpty else { return nil }

        let candidate: String
        if rawComm.hasPrefix("/") {
            let trimmedSlashes = rawComm.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
            guard !trimmedSlashes.isEmpty else { return nil }
            if let lastSlash = trimmedSlashes.lastIndex(of: "/") {
                candidate = String(trimmedSlashes[trimmedSlashes.index(after: lastSlash)...])
            } else {
                candidate = trimmedSlashes
            }
        } else {
            candidate = rawComm
        }

        let cleaned = candidate.trimmingCharacters(in: .whitespacesAndNewlines)
        return cleaned.isEmpty ? nil : cleaned
    }
}
