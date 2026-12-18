import Foundation
import Testing
@testable import AutoStart

struct BootloaderWatcherTests {
    @Test func waitsThePollIntervalWithoutStartingWhenNoBootloaderIsAttached() {
        var starts = 0
        let watcher = BootloaderWatcher(isPresent: { false }, startMouse: { starts += 1 }, log: { _ in })

        #expect(watcher.checkOnce() == BootloaderWatcher.pollInterval)
        #expect(starts == 0)
    }

    @Test func startsTheMouseAndCoolsDownWhenTheBootloaderAppears() {
        var starts = 0
        let watcher = BootloaderWatcher(isPresent: { true }, startMouse: { starts += 1 }, log: { _ in })

        #expect(watcher.checkOnce() == BootloaderWatcher.cooldown)
        #expect(starts == 1)
    }

    @Test func logsAFailedStartAndStillCoolsDown() {
        struct DeviceGone: Error {}
        var log: [String] = []
        let watcher = BootloaderWatcher(
            isPresent: { true }, startMouse: { throw DeviceGone() }, log: { log.append($0) }
        )

        #expect(watcher.checkOnce() == BootloaderWatcher.cooldown)
        #expect(log.last?.hasPrefix("Start failed") == true)
    }
}

struct ServiceExecutableTests {
    @Test func flagsBuildAndTemporaryFolders() {
        let paths = ["/home/u/macflash/.build/release/m711flash", "/tmp/m711flash", "/Users/u/Downloads/m711flash"]
        for path in paths {
            #expect(ServiceExecutable(url: URL(fileURLWithPath: path)).isInTemporaryFolder)
        }
    }

    @Test func acceptsAPermanentFolder() {
        #expect(!ServiceExecutable(url: URL(fileURLWithPath: "/usr/local/bin/m711flash")).isInTemporaryFolder)
    }
}

#if os(macOS)
struct LaunchAgentServiceTests {
    let service = LaunchAgentService(
        executable: URL(fileURLWithPath: "/opt/tools & more/m711flash"),
        home: URL(fileURLWithPath: "/Users/someone")
    )

    @Test func writesTheAgentIntoTheUserLaunchAgentsFolder() {
        #expect(service.definitionFile.path
            == "/Users/someone/Library/LaunchAgents/io.github.renanleonellocastro.m711flash.plist")
    }

    @Test func definitionIsAValidPlistThatRunsWatchAndKeepsItAlive() throws {
        let data = Data(service.definition.utf8)
        let plist = try #require(try PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any])

        #expect(plist["Label"] as? String == "io.github.renanleonellocastro.m711flash")
        #expect(plist["ProgramArguments"] as? [String] == ["/opt/tools & more/m711flash", "watch"])
        #expect(plist["RunAtLoad"] as? Bool == true)
        #expect(plist["KeepAlive"] as? Bool == true)
        #expect(plist["StandardOutPath"] as? String == "/Users/someone/Library/Logs/m711flash.log")
        #expect(plist["StandardErrorPath"] as? String == "/Users/someone/Library/Logs/m711flash.log")
    }
}
#endif

#if os(Linux)
struct SystemdUserServiceTests {
    let service = SystemdUserService(
        executable: URL(fileURLWithPath: "/opt/my tools/m711flash"),
        home: URL(fileURLWithPath: "/home/someone")
    )

    @Test func writesTheUnitIntoTheUserSystemdFolder() {
        #expect(service.definitionFile.path == "/home/someone/.config/systemd/user/m711flash.service")
    }

    @Test func definitionRunsWatchAndRestartsIt() {
        let lines = service.definition.split(separator: "\n").map(String.init)

        #expect(lines.contains("ExecStart=\"/opt/my tools/m711flash\" watch"))
        #expect(lines.contains("Restart=always"))
        #expect(lines.contains("WantedBy=default.target"))
    }
}
#endif
