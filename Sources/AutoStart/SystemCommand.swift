import Foundation

/// Runs a system tool such as launchctl or systemctl, found through PATH.
enum SystemCommand {
    struct Failure: Error, CustomStringConvertible {
        let command: [String]
        let status: Int32

        var description: String {
            "`\(command.joined(separator: " "))` failed with exit status \(status)"
        }
    }

    /// Runs the tool with its output shown, and throws if it fails.
    static func run(_ command: [String]) throws {
        let status = try execute(command, quiet: false)
        guard status == 0 else { throw Failure(command: command, status: status) }
    }

    /// Runs the tool silently, for steps that may fail harmlessly
    /// (for example stopping a service that is not running).
    static func runIgnoringFailure(_ command: [String]) {
        _ = try? execute(command, quiet: true)
    }

    private static func execute(_ command: [String], quiet: Bool) throws -> Int32 {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/env")
        process.arguments = command
        if quiet {
            process.standardOutput = FileHandle.nullDevice
            process.standardError = FileHandle.nullDevice
        }
        try process.run()
        process.waitUntilExit()
        return process.terminationStatus
    }
}
