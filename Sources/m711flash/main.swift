import AutoStart
import Foundation
import HoltekISP

let usage = """
    Usage:
      m711flash probe                              Read the bootloader status (read only)
      m711flash info   <firmware.bin>              Decode and check a vendor firmware file
      m711flash flash  <firmware.bin> <mode>       Erase, program, verify and start the mouse
      m711flash verify <firmware.bin> <mode>       Compare flash with the file, no erase or program
      m711flash start  [firmware.bin] <mode>       Select the user program and start it, no erase or program
      m711flash watch  [--dry-run]                 Keep running and start the mouse whenever the bootloader appears
      m711flash autostart install                  Run `watch` in the background now and at every login
      m711flash autostart uninstall                Stop and remove that background service

    <mode> is --dry-run (print every report, touch nothing) or --confirm (talk to the mouse).
    `start` and `watch` use the M711 memory layout when no firmware file is given.
    """

struct UsageError: Error, CustomStringConvertible {
    var description: String { usage }
}

enum DeviceAction: String {
    case flash, verify
}

enum AutoStartAction: String {
    case install, uninstall
}

enum Mode: String {
    case dryRun = "--dry-run"
    case confirm = "--confirm"

    static func parse(_ argument: String) throws -> Mode {
        guard let mode = Mode(rawValue: argument) else { throw UsageError() }
        return mode
    }
}

/// One command line invocation, parsed from the arguments and then executed.
enum Command {
    case probe
    case info(path: String)
    case device(DeviceAction, path: String, mode: Mode)
    case start(path: String?, mode: Mode)
    case watch(mode: Mode)
    case autoStart(AutoStartAction)

    init(arguments: [String]) throws {
        let name = arguments.first ?? ""
        let rest = Array(arguments.dropFirst())
        switch (name, rest.count) {
        case ("probe", 0):
            self = .probe
        case ("info", 1):
            self = .info(path: rest[0])
        case ("start", 1):
            self = .start(path: nil, mode: try Mode.parse(rest[0]))
        case ("start", 2):
            self = .start(path: rest[0], mode: try Mode.parse(rest[1]))
        case ("watch", 0):
            self = .watch(mode: .confirm)
        case ("watch", 1) where rest[0] == Mode.dryRun.rawValue:
            self = .watch(mode: .dryRun)
        case ("autostart", 1):
            guard let action = AutoStartAction(rawValue: rest[0]) else { throw UsageError() }
            self = .autoStart(action)
        case (_, 2):
            guard let action = DeviceAction(rawValue: name) else { throw UsageError() }
            self = .device(action, path: rest[0], mode: try Mode.parse(rest[1]))
        default:
            throw UsageError()
        }
    }

    func execute() throws {
        switch self {
        case .probe:
            try Self.probe()
        case .info(let path):
            Self.printInfo(try Self.loadImage(path))
        case .device(let action, let path, let mode):
            try Self.run(action, path: path, mode: mode)
        case .start(let path, let mode):
            try Self.startProgram(path: path, mode: mode)
        case .watch(let mode):
            Self.runWatcher(mode: mode)
        case .autoStart(let action):
            try Self.manageAutoStart(action)
        }
    }

    private static func probe() throws {
        let transport = try HIDTransportFactory.open(.holtekBootloader)
        print("Bootloader status: \(try ISPClient(transport: transport).readStatus())")
    }

    private static func run(_ action: DeviceAction, path: String, mode: Mode) throws {
        let image = try loadImage(path)
        printInfo(image)
        let transport = try makeTransport(mode, codeStartWords: image.codeStartWords) { print($0) }
        let client = ISPClient(transport: transport, codeStartWords: image.codeStartWords)
        let flasher = Flasher(client: client, image: image) { print($0) }
        switch action {
        case .flash: try flasher.flash()
        case .verify: try flasher.verifyOnly()
        }
        printFinished(mode)
    }

    /// The firmware file is optional: start only needs its memory layout.
    private static func startProgram(path: String?, mode: Mode) throws {
        var layout = FlashLayout.m711
        if let path {
            let image = try loadImage(path)
            printInfo(image)
            layout = image.layout
        }
        try startMouse(layout: layout, mode: mode) { print($0) }
        printFinished(mode)
    }

    private static func runWatcher(mode: Mode) -> Never {
        // A service sends output to a file, which stdio would buffer; flush every line instead.
        setvbuf(stdout, nil, _IOLBF, 0)
        let log: (String) -> Void = { print("\(timestamp()) \($0)") }
        let dryRunNote = mode == .dryRun ? " (dry run: nothing is sent to the mouse)" : ""
        log("Watching for the bootloader \(USBDeviceID.holtekBootloader)\(dryRunNote)")
        BootloaderWatcher(
            isPresent: { HIDTransportFactory.isPresent(.holtekBootloader) },
            startMouse: { try startMouse(layout: .m711, mode: mode, log: log) },
            log: log
        ).run()
    }

    private static func manageAutoStart(_ action: AutoStartAction) throws {
        let executable = ServiceExecutable.current()
        let home = FileManager.default.homeDirectoryForCurrentUser
        let service = AutoStartServiceFactory.make(executable: executable.url, home: home)
        switch action {
        case .install:
            if executable.isInTemporaryFolder {
                printWarning("\(executable.url.path) is in a temporary or build folder. The service runs "
                    + "this exact file, so move m711flash somewhere permanent and install again.")
            }
            try service.install()
            print("Wrote \(service.definitionFile.path)")
            print("The service runs `\(executable.url.path) watch` now and at every login.")
            service.notes.forEach { print("Note: \($0)") }
            print("See the log with: \(service.logCommand)")
        case .uninstall:
            try service.uninstall()
            print("Stopped the service and removed \(service.definitionFile.path)")
        }
    }

    // MARK: Helpers

    private static func startMouse(layout: FlashLayout, mode: Mode, log: @escaping (String) -> Void) throws {
        let transport = try makeTransport(mode, codeStartWords: layout.codeStartWords, log: log)
        let client = ISPClient(transport: transport, codeStartWords: layout.codeStartWords)
        try ApplicationStarter(client: client, layout: layout, progress: log).start()
    }

    /// A dry run talks to a simulated bootloader that only logs; otherwise the real device is opened.
    private static func makeTransport(
        _ mode: Mode, codeStartWords: Int, log: @escaping (String) -> Void
    ) throws -> HIDTransport {
        switch mode {
        case .dryRun: return SimulatedBootloader(codeStartWords: codeStartWords, log: log)
        case .confirm: return try HIDTransportFactory.open(.holtekBootloader)
        }
    }

    private static func loadImage(_ path: String) throws -> FirmwareImage {
        try FirmwareImage(fileData: Data(contentsOf: URL(fileURLWithPath: path)))
    }

    private static func printInfo(_ image: FirmwareImage) {
        let metadata = image.metadata
        print("Firmware:        \(metadata.description) (version \(metadata.version))")
        print("Runs as device:  \(metadata.applicationDevice)")
        print(String(format: "Chip ID:         0x%04x", image.chipID))
        print("Program memory:  \(image.romWords) words, application from word \(String(format: "0x%04x", image.codeStartWords))")
        print("Pages to flash:  \(image.pageCount) pages of \(image.pageWords) words")
        print(String(format: "Checksum:        0x%08x (matches file)", image.checksum))
    }

    private static func printFinished(_ mode: Mode) {
        print(mode == .dryRun ? "Dry run finished. Nothing was sent to a device." : "Done.")
    }

    private static func printWarning(_ message: String) {
        FileHandle.standardError.write(Data("warning: \(message)\n".utf8))
    }

    private static func timestamp() -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd HH:mm:ss"
        return formatter.string(from: Date())
    }
}

do {
    try Command(arguments: Array(CommandLine.arguments.dropFirst())).execute()
} catch {
    FileHandle.standardError.write(Data("error: \(error)\n".utf8))
    exit(1)
}
