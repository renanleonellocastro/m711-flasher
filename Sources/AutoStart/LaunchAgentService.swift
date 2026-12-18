#if os(macOS)
import Foundation

/// A launchd agent in ~/Library/LaunchAgents, loaded into the user's GUI session.
public struct LaunchAgentService: AutoStartService {
    static let label = "io.github.renanleonellocastro.m711flash"
    static let logFileName = "m711flash.log"
    /// launchd tears a job down asynchronously, so a bootstrap right after a
    /// bootout can fail once. One retry after this pause is enough.
    static let rebootstrapDelay: TimeInterval = 1

    let executable: URL
    let home: URL

    public init(executable: URL, home: URL) {
        self.executable = executable
        self.home = home
    }

    public var definitionFile: URL {
        home.appendingPathComponent("Library/LaunchAgents/\(Self.label).plist")
    }

    var logFile: URL {
        home.appendingPathComponent("Library/Logs/\(Self.logFileName)")
    }

    public var definition: String {
        let log = Self.xmlEscaped(logFile.path)
        return """
            <?xml version="1.0" encoding="UTF-8"?>
            <!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
            <plist version="1.0">
            <dict>
                <key>Label</key>
                <string>\(Self.label)</string>
                <key>ProgramArguments</key>
                <array>
                    <string>\(Self.xmlEscaped(executable.path))</string>
                    <string>watch</string>
                </array>
                <key>RunAtLoad</key>
                <true/>
                <key>KeepAlive</key>
                <true/>
                <key>StandardOutPath</key>
                <string>\(log)</string>
                <key>StandardErrorPath</key>
                <string>\(log)</string>
            </dict>
            </plist>

            """
    }

    public var logCommand: String { "tail -f \"\(logFile.path)\"" }

    public var notes: [String] { [] }

    public func install() throws {
        try writeDefinition()
        // Unload an older copy first so the new definition takes effect.
        SystemCommand.runIgnoringFailure(["launchctl", "bootout", serviceTarget])
        do {
            try bootstrap()
        } catch {
            Thread.sleep(forTimeInterval: Self.rebootstrapDelay)
            try bootstrap()
        }
    }

    public func uninstall() throws {
        SystemCommand.runIgnoringFailure(["launchctl", "bootout", serviceTarget])
        try removeDefinition()
    }

    private func bootstrap() throws {
        try SystemCommand.run(["launchctl", "bootstrap", sessionDomain, definitionFile.path])
    }

    /// The logged in user's GUI session, where per user agents run.
    private var sessionDomain: String { "gui/\(getuid())" }

    private var serviceTarget: String { "\(sessionDomain)/\(Self.label)" }

    private static func xmlEscaped(_ text: String) -> String {
        text.replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
    }
}
#endif
