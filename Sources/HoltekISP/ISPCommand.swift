/// One 8 byte command feature report understood by the Holtek ISP bootloader.
///
/// Byte layouts come from ISPDLL.dll; see PROTOCOL.md for the disassembly
/// address behind each one.
public struct ISPCommand {
    public static let reportLength = 8

    /// Bytes 2 to 7 of a boot selection command: ASCII "iap-hw".
    static let bootSelectionKey: [UInt8] = Array("iap-hw".utf8)
    /// Last byte of an erase command. Mode 1 belongs to an "erase all" path the update never uses.
    static let normalEraseMode: UInt8 = 0

    public enum Code: UInt8 {
        case erasePage = 0x01
        case verify = 0x02
        case program = 0x03
        case writeSession = 0x04
        case pageSize = 0x05
        case bootSelection = 0x06
        case handshake = 0x07
        case runApplication = 0x08
    }

    public let bytes: [UInt8]

    private init(_ code: Code, _ arguments: [UInt8] = []) {
        let padding = Self.reportLength - 1 - arguments.count
        bytes = [code.rawValue] + arguments + [UInt8](repeating: 0, count: padding)
    }

    /// Sent right after the status signature check in ConnectToBootloader.
    public static let handshake = ISPCommand(.handshake)

    /// Opens (`true`) or closes (`false`) a flash write session around erase and program.
    public static func writeSession(open: Bool) -> ISPCommand {
        ISPCommand(.writeSession, [open ? 1 : 0])
    }

    /// Tells the bootloader the flash page size: 64 words (`true`) or 32 words.
    public static func pageSize(isSixtyFourWords: Bool) -> ISPCommand {
        ISPCommand(.pageSize, [isSixtyFourWords ? 1 : 0])
    }

    /// Erases the page that starts at `wordAddress`.
    public static func erasePage(wordAddress: UInt16) -> ISPCommand {
        ISPCommand(.erasePage, littleEndian(wordAddress) + [0, 0, normalEraseMode])
    }

    /// Announces `byteCount` bytes of program data for `wordAddress`, sent next as output reports.
    public static func program(wordAddress: UInt16, byteCount: UInt16) -> ISPCommand {
        ISPCommand(.program, littleEndian(wordAddress) + littleEndian(byteCount))
    }

    /// Announces `byteCount` bytes to compare against flash at `wordAddress`.
    public static func verify(wordAddress: UInt16, byteCount: UInt16) -> ISPCommand {
        ISPCommand(.verify, littleEndian(wordAddress) + littleEndian(byteCount))
    }

    /// Writes the boot selection flags byte (status byte 1), guarded by the "iap-hw" key.
    public static func bootSelection(flags: UInt8) -> ISPCommand {
        ISPCommand(.bootSelection, [flags] + bootSelectionKey)
    }

    /// Leaves the bootloader and jumps to the user program.
    public static let runApplication = ISPCommand(.runApplication)

    private static func littleEndian(_ value: UInt16) -> [UInt8] {
        [UInt8(value & 0xFF), UInt8(value >> 8)]
    }
}
