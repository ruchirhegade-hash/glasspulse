import Darwin
import Foundation

/// Errors thrown while configuring the macOS LaunchAgent Supervisor.
public enum SupervisorError: Error, LocalizedError, Equatable, Sendable {
    case emptyExecutablePath
    case commandFailed(executable: String, arguments: [String], exitCode: Int32)

    public var errorDescription: String? {
        switch self {
        case .emptyExecutablePath:
            return "Supervisor executable path cannot be empty."
        case .commandFailed(let executable, let arguments, let exitCode):
            let args = arguments.joined(separator: " ")
            return "\(executable) \(args) exited with status \(exitCode)."
        }
    }
}

/// Pure builder for the GlassPulse macOS LaunchAgent XML property list.
public enum LaunchAgentPlistBuilder {
    public static let label = "com.glasspulse.app"
    public static let plistFileName = "com.glasspulse.app.plist"

    /// Default log directory at `~/Library/Logs/GlassPulse/`.
    public static func defaultLogsDirectory(
        homeDirectory: URL = FileManager.default.homeDirectoryForCurrentUser
    ) -> URL {
        homeDirectory
            .appendingPathComponent("Library", isDirectory: true)
            .appendingPathComponent("Logs", isDirectory: true)
            .appendingPathComponent("GlassPulse", isDirectory: true)
    }

    /// Returns the dictionary representation of the LaunchAgent property list.
    public static func plistDictionary(
        executablePath: String,
        label: String = LaunchAgentPlistBuilder.label,
        logsDirectory: URL = LaunchAgentPlistBuilder.defaultLogsDirectory()
    ) -> [String: Any] {
        [
            "Label": label,
            "ProgramArguments": [executablePath],
            "RunAtLoad": true,
            "KeepAlive": true,
            "ProcessType": "Interactive",
            "StandardOutPath": logsDirectory.appendingPathComponent("stdout.log", isDirectory: false).path,
            "StandardErrorPath": logsDirectory.appendingPathComponent("stderr.log", isDirectory: false).path,
        ]
    }

    /// Serializes a valid macOS LaunchAgent XML property list using `PropertyListSerialization`.
    public static func buildPlistData(
        executablePath: String,
        label: String = LaunchAgentPlistBuilder.label,
        logsDirectory: URL = LaunchAgentPlistBuilder.defaultLogsDirectory()
    ) throws -> Data {
        guard !executablePath.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw SupervisorError.emptyExecutablePath
        }
        let dictionary = plistDictionary(
            executablePath: executablePath,
            label: label,
            logsDirectory: logsDirectory
        )
        return try PropertyListSerialization.data(
            fromPropertyList: dictionary,
            format: .xml,
            options: 0
        )
    }

    /// Extracts `ProgramArguments[0]` from LaunchAgent plist XML data, or `nil` if invalid/missing.
    public static func parseExecutablePath(from plistData: Data) -> String? {
        guard let raw = try? PropertyListSerialization.propertyList(
            from: plistData,
            options: [],
            format: nil
        ),
              let dictionary = raw as? [String: Any],
              let arguments = dictionary["ProgramArguments"] as? [String],
              let executablePath = arguments.first,
              !executablePath.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        else {
            return nil
        }
        return executablePath
    }
}

/// Command-execution seam used by `SupervisorManager` to drive `/bin/launchctl`.
public protocol SupervisorCommandRunner: Sendable {
    func run(executable: String, arguments: [String]) throws -> Int32
}

/// Production `SupervisorCommandRunner` backed by `Foundation.Process`.
public struct ProcessSupervisorCommandRunner: SupervisorCommandRunner {
    public init() {}

    public func run(executable: String, arguments: [String]) throws -> Int32 {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: executable)
        process.arguments = arguments
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        try process.run()
        process.waitUntilExit()
        return process.terminationStatus
    }
}

/// Current installation state of the user-level LaunchAgent Supervisor.
public enum SupervisorStatus: Equatable, Sendable {
    case enabled(executablePath: String)
    case disabled

    public var isEnabled: Bool {
        switch self {
        case .enabled:
            return true
        case .disabled:
            return false
        }
    }
}

/// Manages the optional user-level macOS LaunchAgent (`com.glasspulse.app`) that launches
/// GlassPulse at login and keeps it running without requiring root privileges.
public final class SupervisorManager: Sendable {
    public static let launchctlPath = "/bin/launchctl"

    public let label: String
    public let launchAgentsDirectory: URL
    public let logsDirectory: URL
    public let userID: UInt32
    private let commandRunner: any SupervisorCommandRunner

    /// Default LaunchAgents directory at `~/Library/LaunchAgents/`.
    public static var defaultLaunchAgentsDirectory: URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library", isDirectory: true)
            .appendingPathComponent("LaunchAgents", isDirectory: true)
    }

    public init(
        label: String = LaunchAgentPlistBuilder.label,
        launchAgentsDirectory: URL = SupervisorManager.defaultLaunchAgentsDirectory,
        logsDirectory: URL = LaunchAgentPlistBuilder.defaultLogsDirectory(),
        userID: UInt32 = getuid(),
        commandRunner: any SupervisorCommandRunner = ProcessSupervisorCommandRunner()
    ) {
        self.label = label
        self.launchAgentsDirectory = launchAgentsDirectory
        self.logsDirectory = logsDirectory
        self.userID = userID
        self.commandRunner = commandRunner
    }

    /// Location of the LaunchAgent plist file (`<launchAgentsDirectory>/<label>.plist`).
    public var plistURL: URL {
        launchAgentsDirectory.appendingPathComponent("\(label).plist", isDirectory: false)
    }

    private var domainTarget: String {
        "gui/\(userID)"
    }

    private var serviceTarget: String {
        "gui/\(userID)/\(label)"
    }

    /// Checks whether the Supervisor LaunchAgent plist is installed and returns its configured executable path.
    public func status() -> SupervisorStatus {
        guard let data = try? Data(contentsOf: plistURL),
              let executablePath = LaunchAgentPlistBuilder.parseExecutablePath(from: data)
        else {
            return .disabled
        }
        return .enabled(executablePath: executablePath)
    }

    /// Installs the LaunchAgent plist atomically and loads it via `launchctl bootstrap`.
    /// Rolls back by deleting the written plist if `launchctl bootstrap` returns non-zero or throws.
    public func enable(executablePath: String) throws {
        let plistData = try LaunchAgentPlistBuilder.buildPlistData(
            executablePath: executablePath,
            label: label,
            logsDirectory: logsDirectory
        )

        try FileManager.default.createDirectory(
            at: launchAgentsDirectory,
            withIntermediateDirectories: true
        )
        try FileManager.default.createDirectory(
            at: logsDirectory,
            withIntermediateDirectories: true
        )
        try plistData.write(to: plistURL, options: [.atomic])

        // Unload any previously registered instance first; ignore not-loaded errors.
        _ = try? commandRunner.run(
            executable: Self.launchctlPath,
            arguments: ["bootout", serviceTarget]
        )

        let bootstrapArgs = ["bootstrap", domainTarget, plistURL.path]
        do {
            let exitCode = try commandRunner.run(
                executable: Self.launchctlPath,
                arguments: bootstrapArgs
            )
            guard exitCode == 0 else {
                try? FileManager.default.removeItem(at: plistURL)
                throw SupervisorError.commandFailed(
                    executable: Self.launchctlPath,
                    arguments: bootstrapArgs,
                    exitCode: exitCode
                )
            }
        } catch {
            try? FileManager.default.removeItem(at: plistURL)
            throw error
        }
    }

    /// Removes the LaunchAgent plist first, then unloads the service via `launchctl bootout`
    /// (ignoring not-loaded errors). Deleting the plist before `bootout` ensures that if
    /// `launchd` terminates this running process during `bootout`, GlassPulse will not relaunch.
    public func disable() throws {
        if FileManager.default.fileExists(atPath: plistURL.path) {
            try FileManager.default.removeItem(at: plistURL)
        }

        _ = try? commandRunner.run(
            executable: Self.launchctlPath,
            arguments: ["bootout", serviceTarget]
        )
    }
}
