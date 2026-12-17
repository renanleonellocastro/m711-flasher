/// The Holtek record stream inside a decoded firmware image (LoadProgdataEx, 0x10009c70).
struct RecordStream {
    enum RecordType: UInt8 {
        case data = 0x65
        case information = 0x88
        case header = 0xC0
    }

    /// Information record tags (payload byte 1), dispatched by the jump table at 0x1000a474.
    static let codeStartOptionTag: UInt8 = 0x12  // handler 0x1000a0c7
    static let explicitCodeStartTag: UInt8 = 0x14  // handler 0x1000a024

    /// Option values (payload byte 2) of the code start record and the code start
    /// they select, in words (0x1000a0e1 to 0x1000a13c). The bootloader lives below it.
    static let codeStartWordsByOption: [UInt8: Int] = [0x65: 0x200, 0x66: 0x200, 0x71: 0x400, 0x72: 0x400]

    struct Record {
        let type: UInt8
        let payload: [UInt8]
    }

    /// Header payload: magic and version words, then entries of four little endian
    /// words (tag, width, mask, value). Tag 0x11 carries the chip ID that EFORMAT.INI
    /// lists (0x0217 is HT68FB560), tag 0x12 the program memory size in words.
    struct Header {
        static let entriesOffset = 4
        static let entryLength = 8
        static let chipIDTag: UInt16 = 0x11
        static let romWordsTag: UInt16 = 0x12

        let chipID: UInt16
        let romWords: Int

        init(payload: [UInt8]) throws {
            var values: [UInt16: UInt16] = [:]
            var offset = Self.entriesOffset
            while offset + Self.entryLength <= payload.count {
                values[Self.word(payload, offset)] = Self.word(payload, offset + 6)
                offset += Self.entryLength
            }
            guard let chipID = values[Self.chipIDTag], let romWords = values[Self.romWordsTag] else {
                throw FirmwareImageError.missingHeader
            }
            self.chipID = chipID
            self.romWords = Int(romWords)
        }

        private static func word(_ bytes: [UInt8], _ offset: Int) -> UInt16 {
            UInt16(bytes[offset]) | UInt16(bytes[offset + 1]) << 8
        }
    }

    /// A data record payload: 4 byte little endian address, the data, and one
    /// trailing byte that ISPDLL ignores (it copies `length - 5` bytes, 0x1000a1c7).
    static let dataAddressLength = 4
    static let dataTrailerLength = 1
    static let programMemoryAddress: UInt32 = 0

    let records: [Record]
    let header: Header
    /// First word of the application area. 0 when the file has no code start record.
    let codeStartWords: Int

    init(_ decoded: [UInt8]) throws {
        records = try Self.split(decoded)
        guard let headerRecord = records.first(where: { $0.type == RecordType.header.rawValue }) else {
            throw FirmwareImageError.missingHeader
        }
        header = try Header(payload: headerRecord.payload)
        codeStartWords = try Self.codeStartWords(in: records)
    }

    func programMemory(byteCount: Int) throws -> [UInt8] {
        guard let record = records.first(where: Self.isProgramMemory) else {
            throw FirmwareImageError.missingProgramMemory
        }
        let data = record.payload.dropFirst(Self.dataAddressLength).dropLast(Self.dataTrailerLength).prefix(byteCount)
        return Array(data) + [UInt8](repeating: 0, count: byteCount - data.count)
    }

    private static func split(_ decoded: [UInt8]) throws -> [Record] {
        var records: [Record] = []
        var offset = 0
        while offset + 3 <= decoded.count {
            let length = Int(decoded[offset + 1]) | Int(decoded[offset + 2]) << 8
            let end = offset + 3 + length
            guard end <= decoded.count else { throw FirmwareImageError.truncatedRecord(offset: offset) }
            records.append(Record(type: decoded[offset], payload: Array(decoded[(offset + 3)..<end])))
            offset = end
        }
        return records
    }

    private static func isProgramMemory(_ record: Record) -> Bool {
        guard record.type == RecordType.data.rawValue, record.payload.count > dataAddressLength else { return false }
        let address = record.payload.prefix(dataAddressLength).reversed().reduce(UInt32(0)) { $0 << 8 | UInt32($1) }
        return address == programMemoryAddress
    }

    private static func codeStartWords(in records: [Record]) throws -> Int {
        let information = records.filter { $0.type == RecordType.information.rawValue && $0.payload.count > 2 }
        if information.contains(where: { $0.payload[1] == explicitCodeStartTag }) {
            throw FirmwareImageError.unsupportedCodeStart
        }
        guard let option = information.first(where: { $0.payload[1] == codeStartOptionTag })?.payload[2] else {
            return 0
        }
        guard let words = codeStartWordsByOption[option] else { throw FirmwareImageError.unsupportedCodeStart }
        return words
    }
}
