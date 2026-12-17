import Foundation
@testable import HoltekISP

/// Builds a small vendor style firmware file in memory, so tests need no real
/// FlashCode.bin. Layout follows FirmwareImage: encoded record stream, CRLF
/// separator, CRLF separated text trailer.
struct SyntheticFirmware {
    static let chipID: UInt16 = 0x0217
    /// 0x200 words of bootloader plus two 32 word pages of application.
    static let romWords: UInt16 = 0x240
    static let codeStartOption: UInt8 = 0x66

    let rom: [UInt8] = (0..<Int(romWords) * 2).map { UInt8($0 & 0xFF) }

    func fileData(checksumOffset: UInt32 = 0) -> Data {
        let decoded = recordStream()
        let checksum = FirmwareImage.checksum(of: decoded) &+ checksumOffset
        let encoded: [UInt8] = decoded.flatMap { byte -> [UInt8] in [0x00, 0xFF - byte] }
        let identity = ["04D9", "FC30", "0112", "Synthetic firmware"]
        let unusedFields = [String](repeating: "00", count: 11)
        let checksumFields = [String(checksum >> 16, radix: 16), String(checksum & 0xFFFF, radix: 16)]
        let trailer = (identity + unusedFields + checksumFields).joined(separator: "\r\n")
        return Data(encoded + FirmwareImage.separator + Array(trailer.utf8))
    }

    private func recordStream() -> [UInt8] {
        let magicAndVersion: [UInt8] = [0xEE, 0x00, 0x01, 0x00]
        let header = magicAndVersion
            + headerEntry(tag: RecordStream.Header.chipIDTag, value: Self.chipID)
            + headerEntry(tag: RecordStream.Header.romWordsTag, value: Self.romWords)
        let information: [UInt8] = [0x00, RecordStream.codeStartOptionTag, Self.codeStartOption]
        let programMemory: [UInt8] = [0, 0, 0, 0] + rom + [0]
        return record(.header, header) + record(.information, information) + record(.data, programMemory)
    }

    /// One header entry: tag, width, mask and value, each a little endian word.
    private func headerEntry(tag: UInt16, value: UInt16) -> [UInt8] {
        littleEndian(tag) + littleEndian(16) + littleEndian(0xFFFF) + littleEndian(value)
    }

    private func record(_ type: RecordStream.RecordType, _ payload: [UInt8]) -> [UInt8] {
        [type.rawValue] + littleEndian(UInt16(payload.count)) + payload
    }

    private func littleEndian(_ value: UInt16) -> [UInt8] {
        [UInt8(value & 0xFF), UInt8(value >> 8)]
    }
}
