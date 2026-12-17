import Foundation
import HoltekISP

let usage = """
    Usage:
      m711flash probe                              Read the bootloader status (read only)
      m711flash info   <firmware.bin>              Decode and check a vendor firmware file
      m711flash flash  <firmware.bin> <mode>       Erase, program, verify and start the mouse
      m711flash verify <firmware.bin> <mode>       Compare flash with the file, no erase or program
      m711flash start  <firmware.bin> <mode>       Select the user program and start it, no erase or program

    <mode> is --dry-run (print every report, touch nothing) or --confirm (talk to the mouse).
    """

struct UsageError: Error, CustomStringConvertible {
    var description: String { usage }
}

enum DeviceAction: String {
    case flash, verify, start
}

enum Mode: String {
    case dryRun = "--dry-run"
    case confirm = "--confirm"
}

/// One command line invocation, parsed from the arguments and then executed.
enum Command {
    case probe
    case info(path: String)
    case device(DeviceAction, path: String, mode: Mode)

    init(arguments: [String]) throws {
        switch arguments.count {
        case 1 where arguments[0] == "probe":
            self = .probe
        case 2 where arguments[0] == "info":
            self = .info(path: arguments[1])
        case 3:
            guard let action = DeviceAction(rawValue: arguments[0]), let mode = Mode(rawValue: arguments[2]) else {
                throw UsageError()
            }
            self = .device(action, path: arguments[1], mode: mode)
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
        }
    }

    private static func probe() throws {
        let transport = try HIDTransportFactory.open(.holtekBootloader)
        print("Bootloader status: \(try ISPClient(transport: transport).readStatus())")
    }

    private static func run(_ action: DeviceAction, path: String, mode: Mode) throws {
        let image = try loadImage(path)
        printInfo(image)
        let transport: HIDTransport = mode == .dryRun
            ? SimulatedBootloader(codeStartWords: image.codeStartWords) { print($0) }
            : try HIDTransportFactory.open(.holtekBootloader)
        let client = ISPClient(transport: transport, codeStartWords: image.codeStartWords)
        let flasher = Flasher(client: client, image: image) { print($0) }
        switch action {
        case .flash: try flasher.flash()
        case .verify: try flasher.verifyOnly()
        case .start: try flasher.startOnly()
        }
        print(mode == .dryRun ? "Dry run finished. Nothing was sent to a device." : "Done.")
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
}

do {
    try Command(arguments: Array(CommandLine.arguments.dropFirst())).execute()
} catch {
    FileHandle.standardError.write(Data("error: \(error)\n".utf8))
    exit(1)
}
