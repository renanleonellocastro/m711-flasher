import Foundation

/// A vendor firmware file (FlashCode.bin) as read by ZXW_FW_Update_Tool.exe.
///
/// File layout (parser at 0x4022f0 in the exe):
/// * an encoded body: byte `i` of the decoded image is `0xFF - file[2 * i + 1]`;
///   the even bytes are filler (decoder at 0x401db0);
/// * four CRLF pairs as a separator, searched backwards from the end;
/// * CRLF separated text fields: vendor ID, product ID, version, description,
///   nine hex bytes (the switch to bootloader feature report), two unused
///   values, and the image checksum split in high and low halves.
///
/// The decoded image is a Holtek record stream: type (1 byte), length
/// (2 bytes, little endian), payload. ISPDLL.dll parses it in LoadProgdataEx
/// (0x10009c70).
public struct FirmwareImage {
    public struct Metadata {
        public let applicationDevice: USBDeviceID
        public let version: String
        public let description: String
        public let expectedChecksum: UInt32
    }

    public let metadata: Metadata
    public let chipID: UInt16
    public let romWords: Int
    /// Program memory contents, exactly `romWords * 2` bytes, padded with 0x00 like ISPDLL.
    public let rom: [UInt8]
    public let checksum: UInt32
    /// Words reserved for the bootloader at the start of program memory. The host
    /// never erases, writes or verifies them; addresses it sends start after them.
    public let codeStartWords: Int

    /// ISPDLL picks 64 word pages above 8K words, 32 below (0x1000a35b).
    public var pageWords: Int { romWords > 0x2000 ? 64 : 32 }
    /// Pages of the application area, the only part the host touches (EraseByPage 0x1000b664).
    public var pageCount: Int { (romWords - codeStartWords) / pageWords }
    /// The application part of `rom`: ISPDLL moves it to the front of its buffer
    /// after loading (0x1000a2aa) and only ever sends these bytes.
    public var applicationArea: [UInt8] { Array(rom[(codeStartWords * 2)...]) }
    /// The page size and code start the start sequence needs.
    public var layout: FlashLayout { FlashLayout(pageWords: pageWords, codeStartWords: codeStartWords) }

    public init(fileData: Data) throws {
        let file = [UInt8](fileData)
        let separator = try Self.separatorOffset(in: file)
        let decoded = Self.decode(file, separatorOffset: separator)
        metadata = try Self.parseMetadata(Array(file[(separator + Self.separator.count)...]))
        checksum = Self.checksum(of: decoded)
        guard checksum == metadata.expectedChecksum else {
            throw FirmwareImageError.checksumMismatch(expected: metadata.expectedChecksum, actual: checksum)
        }
        let records = try RecordStream(decoded)
        chipID = records.header.chipID
        romWords = records.header.romWords
        codeStartWords = records.codeStartWords
        rom = try records.programMemory(byteCount: romWords * 2)
    }

    static let separator: [UInt8] = Array("\r\n\r\n\r\n\r\n".utf8)

    private static func separatorOffset(in file: [UInt8]) throws -> Int {
        let width = separator.count
        guard file.count > width else { throw FirmwareImageError.missingSeparator }
        for start in stride(from: file.count - width, through: 0, by: -1)
        where Array(file[start..<start + width]) == separator {
            return start
        }
        throw FirmwareImageError.missingSeparator
    }

    private static func decode(_ file: [UInt8], separatorOffset: Int) -> [UInt8] {
        let byteCount = (separatorOffset - 1) / 2 + 1
        return (0..<byteCount).map { 0xFF &- file[2 * $0 + 1] }
    }

    /// Sum of little endian 32 bit words, zero padded (0x402470 in the exe).
    static func checksum(of bytes: [UInt8]) -> UInt32 {
        var sum: UInt32 = 0
        for wordStart in stride(from: 0, to: bytes.count, by: 4) {
            for (shift, byte) in bytes[wordStart..<min(wordStart + 4, bytes.count)].enumerated() {
                sum &+= UInt32(byte) << (8 * shift)
            }
        }
        return sum
    }

    private enum TrailerField: Int, CaseIterable {
        case vendorID, productID, version, description
        case checksumHigh = 15, checksumLow = 16
    }

    private static func parseMetadata(_ trailer: [UInt8]) throws -> Metadata {
        let fields = String(decoding: trailer, as: UTF8.self)
            .components(separatedBy: "\r\n")
            .filter { !$0.isEmpty }
        guard fields.count > TrailerField.checksumLow.rawValue else {
            throw FirmwareImageError.malformedTrailer
        }
        func hex(_ field: TrailerField) throws -> Int {
            guard let value = Int(fields[field.rawValue].trimmingCharacters(in: .whitespaces), radix: 16) else {
                throw FirmwareImageError.malformedTrailer
            }
            return value
        }
        return Metadata(
            applicationDevice: USBDeviceID(vendorID: try hex(.vendorID), productID: try hex(.productID)),
            version: fields[TrailerField.version.rawValue],
            description: fields[TrailerField.description.rawValue].trimmingCharacters(in: .whitespaces),
            expectedChecksum: UInt32(try hex(.checksumHigh)) << 16 | UInt32(try hex(.checksumLow))
        )
    }
}

public enum FirmwareImageError: Error, CustomStringConvertible {
    case missingSeparator
    case malformedTrailer
    case checksumMismatch(expected: UInt32, actual: UInt32)
    case truncatedRecord(offset: Int)
    case missingHeader
    case missingProgramMemory
    case unsupportedCodeStart

    public var description: String {
        switch self {
        case .missingSeparator: return "Not a vendor firmware file: CRLF separator not found"
        case .malformedTrailer: return "Firmware metadata trailer is malformed"
        case .checksumMismatch(let expected, let actual):
            return String(format: "Firmware checksum mismatch: file says 0x%08x, data sums to 0x%08x", expected, actual)
        case .truncatedRecord(let offset): return "Truncated record at decoded offset \(offset)"
        case .missingHeader: return "Firmware has no chip header record"
        case .missingProgramMemory: return "Firmware has no program memory record"
        case .unsupportedCodeStart:
            return "Firmware uses a code start setting this tool does not support"
        }
    }
}
