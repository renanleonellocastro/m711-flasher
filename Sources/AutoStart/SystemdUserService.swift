#if os(Linux)
import Foundation

/// A systemd user unit in ~/.config/systemd/user, started with the user session.
public struct SystemdUserService: AutoStartService {
    static let unitName = "m711flash.service"

    let executable: URL
    let home: URL

    public init(executable: URL, home: URL) {
        self.executable = executable
        self.home = home
    }

    public var definitionFile: URL {
        home.appendingPathComponent(".config/systemd/user/\(Self.unitName)")
    }

    public var definition: String {
        """
        [Unit]
        Description=Start the Redragon M711 mouse when it powers up in its bootloader

        [Service]
        ExecStart="\(Self.unitEscaped(executable.path))" watch
        Restart=always
        RestartSec=10

        [Install]
        WantedBy=default.target

        """
    }

    public var logCommand: String { "journalctl --user -u \(Self.unitName) -f" }

    public var notes: [String] {
        ["Without root, the watcher needs the udev rule from linux/99-m711-flasher.rules "
            + "(sudo cp it to /etc/udev/rules.d/, run sudo udevadm control --reload, then replug the mouse)."]
    }

    public func install() throws {
        try writeDefinition()
        try SystemCommand.run(["systemctl", "--user", "daemon-reload"])
        try SystemCommand.run(["systemctl", "--user", "enable", "--now", Self.unitName])
    }

    public func uninstall() throws {
        SystemCommand.runIgnoringFailure(["systemctl", "--user", "disable", "--now", Self.unitName])
        try removeDefinition()
        try SystemCommand.run(["systemctl", "--user", "daemon-reload"])
    }

    /// Inside a quoted ExecStart path, systemd treats backslash, quote and % as special.
    private static func unitEscaped(_ path: String) -> String {
        path.replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "\"", with: "\\\"")
            .replacingOccurrences(of: "%", with: "%%")
    }
}
#endif
