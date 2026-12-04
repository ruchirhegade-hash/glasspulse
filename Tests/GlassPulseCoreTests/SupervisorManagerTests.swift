import Foundation
import os
import Testing
@testable import GlassPulseCore

private struct FakeCommandRunnerError: Error, Equatable {}

private final class FakeSupervisorCommandRunner: SupervisorCommandRunner, Sendable {
    struct Invocation: Equatable, Sendable {
        let executable: String
        let arguments: [String]
    }

    private struct State {
        var invocations: [Invocation] = []
        var exitCodeForSubcommand: [String: Int32] = [:]
        var throwingSubcommands: Set<String> = []
        var onRun: (@Sendable (String, [String]) -> Void)?
    }

    private let state: OSAllocatedUnfairLock<State>

    init(
        exitCodes: [String: Int32] = [:],
        throwingSubcommands: Set<String> = [],
        onRun: (@Sendable (String, [String]) -> Void)? = nil
    ) {
        self.state = OSAllocatedUnfairLock(
            initialState: State(
                exitCodeForSubcommand: exitCodes,
                throwingSubcommands: throwingSubcommands,
                onRun: onRun
            )
        )
    }

    var invocations: [Invocation] {
        state.withLock { $0.invocations }
    }

    func run(executable: String, arguments: [String]) throws -> Int32 {
        let (callback, exitCode, shouldThrow): ((@Sendable (String, [String]) -> Void)?, Int32, Bool) =
            state.withLock { state in
                state.invocations.append(Invocation(executable: executable, arguments: arguments))
                let subcommand = arguments.first ?? ""
                return (
                    state.onRun,
                    state.exitCodeForSubcommand[subcommand] ?? 0,
                    state.throwingSubcommands.contains(subcommand)
                )
            }
        callback?(executable, arguments)
        if shouldThrow {
            throw FakeCommandRunnerError()
        }
        return exitCode
    }
}

@Suite("SupervisorManager")
struct SupervisorManagerTests {
    private static func makeTempDirectories() -> (root: URL, agentsDir: URL, logsDir: URL) {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("GlassPulseSupervisorTests-\(UUID().uuidString)", isDirectory: true)
        let agentsDir = root.appendingPathComponent("LaunchAgents", isDirectory: true)
        let logsDir = root.appendingPathComponent("Logs/GlassPulse", isDirectory: true)
        return (root, agentsDir, logsDir)
    }

    @Test("LaunchAgentPlistBuilder produces Apple-spec XML plist with safe escaping for spaces and special characters")
    func plistBuilderGeneratesValidXML() throws {
        let (root, _, logsDir) = Self.makeTempDirectories()
        defer { try? FileManager.default.removeItem(at: root) }

        let executablePath = "/Applications/My Apps & Tools/GlassPulse <v2>.app/Contents/MacOS/GlassPulse"
        let plistData = try LaunchAgentPlistBuilder.buildPlistData(
            executablePath: executablePath,
            logsDirectory: logsDir
        )

        // Validate round-trip through Apple PropertyListSerialization
        var format: PropertyListSerialization.PropertyListFormat = .binary
        let parsed = try PropertyListSerialization.propertyList(
            from: plistData,
            options: [],
            format: &format
        )
        #expect(format == .xml)

        let dictionary = try #require(parsed as? [String: Any])
        #expect(dictionary["Label"] as? String == "com.glasspulse.app")
        #expect(dictionary["ProgramArguments"] as? [String] == [executablePath])
        #expect(dictionary["RunAtLoad"] as? Bool == true)
        #expect(dictionary["KeepAlive"] as? Bool == true)
        #expect(dictionary["ProcessType"] as? String == "Interactive")
        #expect(
            dictionary["StandardOutPath"] as? String
                == logsDir.appendingPathComponent("stdout.log").path
        )
        #expect(
            dictionary["StandardErrorPath"] as? String
                == logsDir.appendingPathComponent("stderr.log").path
        )
        #expect(LaunchAgentPlistBuilder.parseExecutablePath(from: plistData) == executablePath)

        // Rejects empty executable paths
        #expect(throws: SupervisorError.emptyExecutablePath) {
            _ = try LaunchAgentPlistBuilder.buildPlistData(executablePath: "   ", logsDirectory: logsDir)
        }
    }

    @Test("SupervisorManager enables, reports status, handles paths with spaces, and disables cleanly")
    func enableStatusAndDisableFlow() throws {
        let (root, agentsDir, logsDir) = Self.makeTempDirectories()
        defer { try? FileManager.default.removeItem(at: root) }

        // Simulate launchctl bootout returning exit code 3 (service not currently loaded)
        let runner = FakeSupervisorCommandRunner(exitCodes: ["bootout": 3, "bootstrap": 0])
        let manager = SupervisorManager(
            launchAgentsDirectory: agentsDir,
            logsDirectory: logsDir,
            userID: 501,
            commandRunner: runner
        )

        #expect(manager.plistURL == agentsDir.appendingPathComponent("com.glasspulse.app.plist"))
        #expect(manager.status() == .disabled)
        #expect(manager.status().isEnabled == false)

        let executablePath = "/Applications/GlassPulse v2/GlassPulse.app/Contents/MacOS/GlassPulse"
        try manager.enable(executablePath: executablePath)

        #expect(FileManager.default.fileExists(atPath: manager.plistURL.path))
        #expect(FileManager.default.fileExists(atPath: logsDir.path))
        #expect(manager.status() == .enabled(executablePath: executablePath))
        #expect(manager.status().isEnabled == true)

        #expect(
            runner.invocations == [
                .init(executable: "/bin/launchctl", arguments: ["bootout", "gui/501/com.glasspulse.app"]),
                .init(executable: "/bin/launchctl", arguments: ["bootstrap", "gui/501", manager.plistURL.path]),
            ]
        )

        // Disabling runs bootout and deletes the plist file
        try manager.disable()

        #expect(!FileManager.default.fileExists(atPath: manager.plistURL.path))
        #expect(manager.status() == .disabled)
        #expect(
            runner.invocations.last
                == .init(executable: "/bin/launchctl", arguments: ["bootout", "gui/501/com.glasspulse.app"])
        )

        // Second disable is idempotent even when plist is already absent
        try manager.disable()
        #expect(manager.status() == .disabled)
    }

    @Test("SupervisorManager deletes plist before calling launchctl bootout on disable")
    func disableDeletesPlistBeforeBootout() throws {
        let (root, agentsDir, logsDir) = Self.makeTempDirectories()
        defer { try? FileManager.default.removeItem(at: root) }

        let expectedPlistURL = agentsDir.appendingPathComponent("com.glasspulse.app.plist")
        let plistExistedAtBootout = OSAllocatedUnfairLock(initialState: [Bool]())

        let runner = FakeSupervisorCommandRunner(
            exitCodes: ["bootout": 0, "bootstrap": 0]
        ) { _, arguments in
            if arguments.first == "bootout" {
                let exists = FileManager.default.fileExists(atPath: expectedPlistURL.path)
                plistExistedAtBootout.withLock { $0.append(exists) }
            }
        }
        let manager = SupervisorManager(
            launchAgentsDirectory: agentsDir,
            logsDirectory: logsDir,
            userID: 501,
            commandRunner: runner
        )

        try manager.enable(executablePath: "/Applications/GlassPulse.app/Contents/MacOS/GlassPulse")
        #expect(FileManager.default.fileExists(atPath: manager.plistURL.path))

        try manager.disable()

        // First bootout occurred during enable (when plist existed); second occurred during disable AFTER deletion.
        let observations = plistExistedAtBootout.withLock { $0 }
        #expect(observations == [true, false])
        #expect(!FileManager.default.fileExists(atPath: manager.plistURL.path))
        #expect(manager.status() == .disabled)
    }

    @Test("SupervisorManager rolls back plist on launchctl bootstrap failure or throw and treats corrupt plists as disabled")
    func bootstrapFailureAndCorruptPlist() throws {
        let (root, agentsDir, logsDir) = Self.makeTempDirectories()
        defer { try? FileManager.default.removeItem(at: root) }

        let failingRunner = FakeSupervisorCommandRunner(exitCodes: ["bootout": 3, "bootstrap": 5])
        let manager = SupervisorManager(
            launchAgentsDirectory: agentsDir,
            logsDirectory: logsDir,
            userID: 502,
            commandRunner: failingRunner
        )

        #expect(
            throws: SupervisorError.commandFailed(
                executable: "/bin/launchctl",
                arguments: ["bootstrap", "gui/502", manager.plistURL.path],
                exitCode: 5
            )
        ) {
            try manager.enable(executablePath: "/usr/local/bin/GlassPulse")
        }

        // Failed bootstrap must roll back the plist so status() accurately reports .disabled
        #expect(!FileManager.default.fileExists(atPath: manager.plistURL.path))
        #expect(manager.status() == .disabled)

        // Thrown error during bootstrap also rolls back the plist cleanly
        let throwingRunner = FakeSupervisorCommandRunner(
            exitCodes: ["bootout": 3],
            throwingSubcommands: ["bootstrap"]
        )
        let throwingManager = SupervisorManager(
            launchAgentsDirectory: agentsDir,
            logsDirectory: logsDir,
            userID: 502,
            commandRunner: throwingRunner
        )

        #expect(throws: FakeCommandRunnerError.self) {
            try throwingManager.enable(executablePath: "/usr/local/bin/GlassPulse")
        }
        #expect(!FileManager.default.fileExists(atPath: throwingManager.plistURL.path))
        #expect(throwingManager.status() == .disabled)

        // Corrupt plist file on disk reports .disabled safely
        try Data("not a valid plist".utf8).write(to: manager.plistURL)
        #expect(manager.status() == .disabled)
    }
}
