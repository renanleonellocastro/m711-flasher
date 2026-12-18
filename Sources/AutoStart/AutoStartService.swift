import Foundation

/// A per user background service that runs `m711flash watch` at login.
public protocol AutoStartService {
    /// The file that describes the service to the system service manager.
    var definitionFile: URL { get }
    /// The contents written to `definitionFile`.
    var definition: String { get }
    /// A shell command that shows the watcher log.
    var logCommand: String { get }
    /// Extra steps the user may still need after installing.
    var notes: [String] { get }

    /// Writes the definition and starts the service now and at every login.
    func install() throws
    /// Stops the service and removes the definition.
    func uninstall() throws
}

extension AutoStartService {
    func writeDefinition() throws {
        let folder = definitionFile.deletingLastPathComponent()
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try definition.write(to: definitionFile, atomically: true, encoding: .utf8)
    }

    func removeDefinition() throws {
        guard FileManager.default.fileExists(atPath: definitionFile.path) else { return }
        try FileManager.default.removeItem(at: definitionFile)
    }
}

/// Picks the service manager native to the running platform.
public enum AutoStartServiceFactory {
    public static func make(executable: URL, home: URL) -> AutoStartService {
        #if os(macOS)
        return LaunchAgentService(executable: executable, home: home)
        #elseif os(Linux)
        return SystemdUserService(executable: executable, home: home)
        #else
        #error("Unsupported platform: only macOS and Linux have an autostart service")
        #endif
    }
}
